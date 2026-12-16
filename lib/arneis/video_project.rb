# Arneis::VideoProject - Core orchestration for video media generation.
# Handles hydration, validation, and execution of a media project plan.
# Refurbished for hierarchical subfolders (video/sceneX/, marketing/).

require "yaml"
require "fileutils"
require "rainbow"
require "json"
require "time"
require "open3"
require_relative "diction"
require_relative "av_rater"

module Arneis
  class VideoProject
    MAX_KEYFRAME_REFERENCES = 14 # Nano Banana multimodal input cap

    attr_reader :project_title, :scenes, :output_path, :data, :metadata
    # Injectable for specs; defaults to a real Arneis::AvRater (util/av_rater.py) when auto-rating.
    attr_writer :av_rater

    def initialize(yaml_path)
      puts Rainbow("💧 Hydrating and validating project from #{yaml_path}...").cyan
      @yaml_path = yaml_path

      # Step 1: Hydrate (Deep Merge with Template)
      h_result = Arneis::Hydrator.hydrate(yaml_path)
      unless h_result[:success]
        # Hydration errors are also critical
        error = Arneis::Schema::ValidationError.new("Hydration Failed: #{h_result[:message]}", {hydration: [h_result[:message]]}, yaml_path)
        puts error.report
        raise error
      end

      # Step 2: Validate against Schema
      full_data = h_result[:data]
      contract = Arneis::Schema.contract_for(full_data["kind"])

      unless contract
        raise "Unknown project kind: #{full_data["kind"]}"
      end

      val_result = contract.new.call(full_data)
      unless val_result.success?
        error = Arneis::Schema::ValidationError.new("Validation Error", val_result.errors.to_h, yaml_path)
        puts error.report
        raise error
      end

      # Step 3: Extract Spec
      @data = full_data["spec"]
      @metadata = full_data["metadata"]
      @project_title = @data["project_title"]
      @scenes = @data["scenes"]
      @mutex = Thread::Mutex.new
    end

    def initialize_output(output_path)
      FileUtils.mkdir_p(output_path) unless Dir.exist?(output_path)
      @output_path = output_path

      # Copy YAML to output folder for resumption
      FileUtils.cp(@yaml_path, File.join(output_path, File.basename(@yaml_path))) if @yaml_path

      # Create initial state file
      state_file = File.join(output_path, ".state.yaml")
      state = {
        "original_command" => "arnectl " + ARGV.join(" "),
        "project_title" => @project_title,
        "status" => "initialized",
        "scenes" => @scenes.map { |s| s.merge("status" => "pending") },
        "background_music" => @data["background_music"] ? {"status" => "pending", "prompt" => @data["background_music"]["prompt"]} : nil,
        "montage" => {"status" => "pending"},
        "marketing" => {"status" => "pending"}
      }
      File.write(state_file, state.to_yaml)
    end

    def process(async: true, verify: false, dryrun: false, eval: true)
      @dryrun = dryrun
      @rating_threads = []
      if dryrun
        puts Rainbow("🌵 [DRYRUN] Validation complete. Running orchestration with MOCKS...").yellow
      else
        update_project_status("in_progress")
      end

      state_file = File.join(@output_path, ".state.yaml")
      current_state = begin
        YAML.load_file(state_file)
      rescue
        {"scenes" => [], "status" => "initialized"}
      end

      pre_completed = []
      current_state["scenes"]&.each { |s| pre_completed << "scene_#{s["scene"]}" if s["status"] == "done" || s["status"] == "verified" }
      pre_completed << "background_music" if current_state["background_music"] && (current_state["background_music"]["status"] == "done" || current_state["background_music"]["status"] == "verified")

      orchestrator = Orchestrator.new(async: async, pre_completed: pre_completed, verify: verify, eval: eval)
      gemini_generator = Generator::Gemini.new
      veo_generator = Generator::Veo.new
      imagen_generator = Generator::Imagen.new
      lyria_generator = Generator::Lyria.new
      marketing_generator = Generator::Marketing.new
      gif_generator = Generator::Gif.new
      scene_task_ids = []

      # 1. Scene Tasks (Subfolders: video/sceneX/)
      @scenes.each do |scene|
        scene_id = "scene_#{scene["scene"]}"
        scene_task_ids << scene_id

        state_scene = current_state["scenes"]&.find { |s| s["scene"] == scene["scene"] }
        if state_scene && (state_scene["status"] == "done" || state_scene["status"] == "verified")
          puts Rainbow("  ⏭️  Skipping Scene #{scene["scene"]} (already done)").blue
          next
        end

        veo_output = File.join(@output_path, "video", "scene_#{scene["scene"]}", "video.mp4")

        # Define the check_status_block for this task
        check_status_proc = lambda do
          # Load the latest state to get the operation_id
          latest_state_scene = YAML.load_file(state_file)["scenes"]&.find { |s| s["scene"] == scene["scene"] }
          if latest_state_scene && latest_state_scene["operation_id"]
            res = veo_generator.check_status(latest_state_scene["operation_id"], veo_output)
            if res[:status] == "done"
              validate_scene(scene, veo_output) # Validate after it's done polling
            elsif res[:status] == "failed"
              update_scene_status(scene["scene"], "failed", res[:message])
            end
            res
          else
            update_scene_status(scene["scene"], "failed", "No operation_id found for polling")
            {status: "failed", message: "No operation_id found for polling"}
          end
        end

        orchestrator.add_task(scene_id, outputs: {veo_output => :video}, intent_prompt: scene["description"], check_status_block: check_status_proc) do
          scene_dir = File.dirname(veo_output)
          FileUtils.mkdir_p(scene_dir)

          # If we are resuming and already polling, the orchestrator's polling mechanism will handle it
          # This block should only initiate new generations or re-try failed ones
          state_scene = YAML.load_file(state_file)["scenes"]&.find { |s| s["scene"] == scene["scene"] }
          if state_scene && state_scene["status"] == "polling"
            # If already polling, simply return polling status to Orchestrator, it will then use check_status_proc
            next {status: "polling", operation_id: state_scene["operation_id"]}
          end

          update_scene_status(scene["scene"], "in_progress")
          begin
            prompt_request = "Enhance this video scene description: #{scene["description"]}"
            diction = diction_guidance(scene["description"])
            prompt_request += "\n\n#{diction}" if diction
            feedback_text = latest_feedback_for(state_scene)
            if feedback_text
              puts Rainbow("  💬 [FEEDBACK] Applying director feedback to Scene #{scene["scene"]}: #{feedback_text}").cyan
              prompt_request += "\n\nCRITICAL DIRECTOR FEEDBACK (MUST APPLY): #{feedback_text}"
            end

            # Stage A (character consistency): Nano Banana keyframe from reference photos, then image-to-video.
            character_ids = effective_character_ids(scene)
            keyframe_path = nil
            update_scene_fields(scene["scene"], "characters" => character_ids, "keyframe" => nil, "keyframe_model" => nil)
            unless character_ids.empty?
              kf = generate_keyframe(scene, character_ids, feedback_text, scene_dir, imagen_generator, dryrun: dryrun)
              unless kf[:success]
                update_scene_status(scene["scene"], "failed", kf[:error])
                next {status: "failed", message: kf[:error]}
              end
              keyframe_path = kf[:path]
              prompt_request += "\n\n#{image_to_video_guidance(kf[:characters])}"
            end

            enhance_instruction = "You are an expert video prompt engineer for Veo. Rewrite the scene into ONE single, vivid, cinematic video prompt (max ~120 words). " \
              "NEVER name copyrighted characters, celebrities, real people, films or brands (e.g. Spider-Man, Mr. Bean, Tom Cruise, James Bond, Mission Impossible): " \
              "describe them generically instead (e.g. 'a masked acrobatic hero in a red-and-blue suit', 'a clumsy deadpan comedian in a tweed jacket'). " \
              "Output ONLY that prompt: no options, no headings, no markdown, no preamble."
            if diction
              enhance_instruction += " The scene has SPOKEN DIALOGUE: keep every line verbatim inside double quotes, state who speaks it and the voice " \
                "(e.g. 'native Italian speaker from Emilia-Romagna, natural Italian prosody'), and include the pronunciation hints given " \
                "(e.g. 'Zurigo, pronounced zoo-REE-go'). No subtitles or on-screen text."
            end
            if keyframe_path
              enhance_instruction += " The video STARTS from a provided first-frame image: describe the motion, action and camera movement continuing from that frame, " \
                "refer to the people as they appear in the frame (e.g. 'the man in the yellow polo') and keep them IDENTICAL (same face, hair, clothing); never introduce a different person."
            end
            enhancement = gemini_generator.generate(prompt_request, system_instruction: enhance_instruction)
            enhanced_prompt = enhancement[:content]
            File.write(File.join(scene_dir, "prompt.txt"), enhanced_prompt)

            veo_opts = {asset_id: "Scene#{scene["scene"]}.video", async: true, model: selected_model(:video)}
            veo_opts[:image] = keyframe_path if keyframe_path
            res = veo_generator.generate(enhanced_prompt, veo_output, **veo_opts)

            if res[:status] == "polling"
              update_scene_status(scene["scene"], "polling", nil, res[:operation_id])
              res # Return polling status to Orchestrator
            elsif res[:status] == "done"
              validate_scene(scene, veo_output)
              {status: "done"} # Return done status to Orchestrator
            else
              update_scene_status(scene["scene"], "failed", "Generation failed")
              {status: "failed", message: "Generation failed"} # Return failed status
            end
          rescue => e
            # Never leave a card stuck in in_progress: persist the failure so the UI stops spinning
            update_scene_status(scene["scene"], "failed", Config.sanitize(e.message.to_s.lines.first(3).join.strip))
            raise e
          end
        end
      end

      # 2. Project-wide Music Task
      music_id = "background_music"
      if @data["background_music"]
        music_output = File.join(@output_path, "audio", "background_music.wav")
        music_state = current_state["background_music"]
        unless music_state && %w[done verified].include?(music_state["status"])
          orchestrator.add_task(music_id, outputs: {music_output => :audio}, intent_prompt: @data["background_music"]["prompt"]) do
            update_task_status("background_music", "in_progress")
            FileUtils.mkdir_p(File.dirname(music_output))

            music_prompt = @data["background_music"]["prompt"]
            music_fb = latest_feedback_for(music_state)
            music_prompt = "#{music_prompt}. Director feedback: #{music_fb}" if music_fb

            begin
              lyria_generator.generate(music_prompt, music_output, asset_id: "Project.music")
              update_task_status("background_music", "done")
            rescue => e
              update_task_status("background_music", "failed", Config.sanitize(e.message.to_s.lines.first(3).join.strip))
              raise e
            end
          end
        end
        scene_task_ids << music_id
      end

      # 3. Final Montage (Deterministic ffmpeg)
      montage_id = "montage"
      output_filename = @data["output_filename"] || "final_video.mp4"
      final_video_output = File.join(@output_path, output_filename)

      orchestrator.add_task(montage_id, dependencies: scene_task_ids, outputs: {final_video_output => :video}, intent_prompt: "A montage of all scenes: #{@project_title}") do
        update_project_status("in_progress")
        remux!(dryrun: dryrun)
      end

      # 4. Marketing Task
      marketing_id = "marketing"
      orchestrator.add_task(marketing_id, dependencies: [montage_id]) do
        update_task_status("marketing", "in_progress")
        marketing_dir = File.join(@output_path, "marketing")

        context = "A promotional video project: #{@project_title}"
        marketing_generator.generate_all(@project_title, context, marketing_dir)
        update_task_status("marketing", "done")
      end

      # 5. GIF Post-Production Task
      gif_id = "post_production_gif"
      gif_output = final_video_output.sub(/\.mp4$/, ".gif")
      orchestrator.add_task(gif_id, dependencies: [montage_id], outputs: {gif_output => :image}) do
        gif_generator.generate(final_video_output, gif_output)
      end

      orchestrator.run
      join_rating_threads
      update_project_status(final_project_status)
    end

    def remux!(dryrun: false)
      puts Rainbow("🎬 [MONTAGE] Rendering final trailer (title card + timeline clips + music)...").magenta
      update_task_status("montage", "in_progress")

      final_video_output = primary_artifact
      clips = []
      missing = []
      persisted_scenes.each do |s|
        path = File.join(@output_path, "video", "scene_#{s["scene"]}", "video.mp4")
        if File.exist?(path) && !File.exist?("#{path}.mock")
          clips << {id: "scene_#{s["scene"]}", path: File.expand_path(path), in_sec: s["in_sec"].to_f, out_sec: s["out_sec"]&.to_f, label: s["title"] || s["description"]}
        else
          missing << "scene_#{s["scene"]}"
        end
      end
      puts Rainbow("  ⚠️  Skipping scenes without a real video: #{missing.join(", ")}").yellow unless missing.empty?

      mock = dryrun || !Config.no_mock?
      if clips.empty? && !mock
        update_task_status("montage", "failed", "No scene video files found to remux (missing: #{missing.join(", ")})")
        return {success: false, error: "No scene video files found to remux"}
      end

      music = File.join(@output_path, "audio", "background_music.wav")
      music = nil unless File.exist?(music) && !File.exist?("#{music}.mock")

      res = Montage.new(
        clips: clips,
        output: File.expand_path(final_video_output),
        title: @data["trailer_title"] || @project_title,
        subtitle: @data["trailer_subtitle"],
        end_text: @data.key?("end_text") ? @data["end_text"] : "Buon compleanno!",
        music: music,
        music_volume: (@data["music_volume"] || 0.25).to_f,
        transition_sec: (@data["transition_sec"] || 0.5).to_f,
        dryrun: mock
      ).render

      if res[:success]
        update_task_status("montage", "done")
        puts Rainbow("  ✅ [MONTAGE] Saved to #{final_video_output} (#{res[:duration_sec]}s)").green
        res.merge(mocked: mock)
      else
        update_task_status("montage", "failed", res[:error].to_s.lines.last(3).join.strip)
        puts Rainbow("  ❌ [MONTAGE] ffmpeg failed: #{res[:error]}").red
        res
      end
    end

    def primary_artifact
      output_filename = @data["output_filename"] || "final_video.mp4"
      File.join(@output_path, output_filename)
    end

    private

    # Effective characters for a scene: scene override > Studio runtime override (.state.yaml) > project spec.
    # An explicit empty array at any level means "no characters".
    def effective_character_ids(scene)
      ids = if scene.is_a?(Hash) && scene.key?("characters")
        scene["characters"]
      else
        state = load_state_safely
        if state.is_a?(Hash) && state.key?("characters") && !state["characters"].nil?
          state["characters"]
        else
          @data["characters"]
        end
      end
      Array(ids).map { |c| c.to_s.strip }.reject(&:empty?).uniq
    end

    def load_state_safely
      YAML.load_file(File.join(File.expand_path(@output_path), ".state.yaml"))
    rescue
      nil
    end

    def keyframe_model
      load_state_safely&.dig("models", "keyframe") || Models::IMAGEN_DEFAULT
    end

    def keyframe_prompt(scene, characters, feedback_text)
      people = characters.map(&:prompt_context).join(" | ")
      prompt = "Cinematic 16:9 film still: the very FIRST FRAME of this video scene: #{scene["description"]}."
      prompt += " CRITICAL DIRECTOR FEEDBACK (MUST APPLY): #{feedback_text}." if feedback_text
      prompt += " Featuring: #{people}."
      prompt + " #{identity_lock(characters)} Photorealistic, natural cinematic lighting, no text, no watermarks."
    end

    def identity_lock(characters)
      names = characters.map(&:name).join(" and ")
      notes = characters.filter_map { |c| c.identity_notes && "#{c.name}: #{c.identity_notes}" }
      lock = "The face and identity of #{names} MUST match the reference photos EXACTLY (same facial features, hair, eyewear or lack of it, facial hair or lack of it, skin tone, build, age)."
      notes.empty? ? lock : "#{lock} #{notes.join(" ")}"
    end

    def image_to_video_guidance(characters)
      names = characters.map(&:name).join(" and ")
      "FIRST FRAME PROVIDED: the video starts from a keyframe showing #{names}. Describe the action and motion continuing from that frame; " \
        "keep the person(s) identical to the first frame for the whole clip. #{characters.filter_map(&:identity_notes).join(" ")}".strip
    end

    # Stage A: generate video/scene_N/keyframe.png with Nano Banana from the characters' reference photos.
    # Returns {success:, path:, characters:} or {success: false, error:}. Never falls back to text-to-video.
    def generate_keyframe(scene, character_ids, feedback_text, scene_dir, imagen_generator, dryrun: false)
      characters = character_ids.map { |id| [id, Character.find(id)] }
      missing = characters.select { |_, c| c.nil? }.map(&:first)
      return {success: false, error: "Keyframe failed: unknown character(s) #{missing.join(", ")}"} unless missing.empty?

      characters = characters.map(&:last)
      refs = characters.flat_map(&:consistency_images).first(MAX_KEYFRAME_REFERENCES)
      no_refs = characters.select { |c| c.consistency_images.empty? }.map(&:id)
      return {success: false, error: "Keyframe failed: no reference photos for character(s) #{no_refs.join(", ")}"} unless no_refs.empty?

      keyframe = File.join(scene_dir, "keyframe.png")
      model = keyframe_model
      puts Rainbow("  🖼️  [KEYFRAME] Scene #{scene["scene"]}: #{characters.map(&:name).join(", ")} (#{refs.size} refs, #{model})").magenta
      res = imagen_generator.generate(keyframe_prompt(scene, characters, feedback_text), keyframe,
        asset_id: "Scene#{scene["scene"]}.keyframe", aspect_ratio: "16:9", reference_images: refs,
        model: model, vertex: true, identity_note: identity_lock(characters))

      mocked_ok = res.is_a?(Hash) && res[:status] == "mocked" && (dryrun || Config.dryrun?)
      real_ok = res.is_a?(Hash) && res[:status] == "done" && File.exist?(keyframe)
      unless real_ok || mocked_ok
        return {success: false, error: "Keyframe generation failed (character consistency, status=#{res.is_a?(Hash) ? res[:status] : res.inspect}); refusing text-to-video fallback"}
      end

      update_scene_fields(scene["scene"], "keyframe" => relative_to_output(keyframe), "keyframe_model" => model)
      {success: true, path: keyframe, characters: characters}
    rescue => e
      {success: false, error: "Keyframe generation failed: #{Config.sanitize(e.message.to_s.lines.first(3).join.strip)}"}
    end

    def relative_to_output(path)
      File.expand_path(path).delete_prefix(File.expand_path(@output_path) + File::SEPARATOR)
    end

    # Set (or delete, when value is nil) arbitrary keys on a scene in .state.yaml.
    def update_scene_fields(scene_num, fields)
      @mutex.synchronize do
        state_file = File.join(File.expand_path(@output_path), ".state.yaml")
        state = YAML.load_file(state_file)
        scene = state["scenes"]&.find { |s| s["scene"] == scene_num }
        if scene
          fields.each { |k, v| v.nil? ? scene.delete(k) : scene[k] = v }
          File.write(state_file, state.to_yaml)
        end
      end
    end

    def persisted_scenes
      state_file = File.join(File.expand_path(@output_path), ".state.yaml")
      return @scenes unless File.exist?(state_file)

      state = YAML.load_file(state_file)
      (state["scenes"].is_a?(Array) && !state["scenes"].empty?) ? state["scenes"] : @scenes
    rescue
      @scenes
    end

    def latest_feedback_for(item_state)
      return nil unless item_state.is_a?(Hash)

      fb = item_state["feedback"].to_s.strip
      return fb unless fb.empty?

      history = item_state["feedback_history"]
      if history.is_a?(Array) && !history.empty?
        last = history.last
        return last.is_a?(Hash) ? last["text"].to_s.strip : last.to_s.strip
      end
      nil
    end

    def update_task_status(task_key, status, error_msg = nil)
      task_key = task_key.to_s
      @mutex.synchronize do
        state_file = File.join(File.expand_path(@output_path), ".state.yaml")
        state = YAML.load_file(state_file)
        state[task_key] ||= {}
        state[task_key]["status"] = status
        if status == "in_progress"
          state[task_key]["started_at"] = Time.now.iso8601
          state[task_key].delete("error")
        end
        state[task_key]["error"] = error_msg if error_msg
        File.write(state_file, state.to_yaml)
      end
    end

    def selected_model(kind)
      state = YAML.load_file(File.join(File.expand_path(@output_path), ".state.yaml"))
      state.dig("models", kind.to_s) || ((kind.to_s == "video") ? Models::VEO_DEFAULT : ModelCatalog.default_id(kind))
    rescue
      (kind.to_s == "video") ? Models::VEO_DEFAULT : ModelCatalog.default_id(kind)
    end

    def final_project_status
      state = YAML.load_file(File.join(File.expand_path(@output_path), ".state.yaml"))
      statuses = (state["scenes"] || []).map { |s| s["status"] }
      statuses << state.dig("background_music", "status") if state["background_music"].is_a?(Hash)
      statuses << state.dig("montage", "status") if state["montage"].is_a?(Hash)
      statuses.include?("failed") ? "failed" : "done"
    rescue
      "done"
    end

    # Diction block (verbatim dialogue + Italian stress hints) for a scene description, or nil without dialogue.
    def diction_guidance(description)
      @diction ||= Diction.load("it")
      @diction.prompt_guidance(description, romagnolo: !!@data["romagnolo"])
    rescue => e
      warn "⚠️  [DICTION] #{e.message}"
      nil
    end

    def autorate?(veo_output)
      AvRater.autorate_enabled? && !@dryrun && !Config.dryrun? && File.exist?(veo_output) && !File.exist?("#{veo_output}.mock")
    end

    # Auto-rate hook: rate a freshly verified clip in the background. Rating failures never fail the scene.
    def schedule_autorate(scene_num, veo_output)
      return unless autorate?(veo_output)
      return if @av_rater.nil? && ENV["RSPEC_RUNNING"] == "true" # unit tests never call real Gemini

      rater = @av_rater || AvRater.new
      dir = File.expand_path(@output_path)
      (@rating_threads ||= []) << Thread.new do
        puts Rainbow("  🎧 [AV RATER] Rating Scene #{scene_num} (video + audio)...").cyan
        scene = Array(load_state_safely&.dig("scenes")).find { |s| s["scene"] == scene_num } || {}
        kf = scene["keyframe"] ? File.join(dir, scene["keyframe"]) : nil
        r = rater.rate_clip(video: veo_output, scene_text: scene["description"].to_s, keyframe: kf)
        # Same mutex as every other .state.yaml write in this process, so status updates and ratings never clobber.
        @mutex.synchronize do
          AvRater.persist_clip!(dir, scene_num, r)
          AvRater.refresh_total!(dir)
        end
        puts Rainbow("  🎧 [AV RATER] Scene #{scene_num}: overall #{r["overall"]} (video #{r["video_quality"]}, audio #{r["audio_quality"]})").cyan
      rescue => e
        warn Rainbow("  ⚠️  [AV RATER] Scene #{scene_num} rating failed (scene kept): #{Config.sanitize(e.message.to_s.lines.first(2).join.strip)}").yellow
      end
    end

    def join_rating_threads
      Array(@rating_threads).each { |t| t.join(AvRater::DEFAULT_TIMEOUT_SEC + 60) }
      @rating_threads = []
    end

    def validate_scene(scene, veo_output)
      puts "  🛡️  Validating scene #{scene["scene"]} artifact..."
      v_result = Validator.validate_and_rename!(veo_output, :video)
      if v_result[:success]
        update_scene_status(scene["scene"], "verified")
        schedule_autorate(scene["scene"], veo_output)
      else
        update_scene_status(scene["scene"], "failed", v_result[:message])
      end
    end

    def update_scene_status(scene_num, status, error_msg = nil, operation_id = nil)
      @mutex.synchronize do
        state_file = File.join(File.expand_path(@output_path), ".state.yaml")
        state = YAML.load_file(state_file)
        scene = state["scenes"].find { |s| s["scene"] == scene_num }
        if scene
          scene["status"] = status
          if status == "in_progress"
            scene["started_at"] = Time.now.iso8601
            scene["model"] = selected_model(:video)
            scene.delete("error")
          end
          scene["finished_at"] = Time.now.iso8601 if %w[done verified failed].include?(status)
          scene["error"] = error_msg if error_msg
          if error_msg
            hint = Generator::Veo.error_hint(error_msg)
            hint ? (scene["error_hint"] = hint) : scene.delete("error_hint")
          elsif status == "in_progress"
            scene.delete("error_hint")
          end
          scene["operation_id"] = operation_id if operation_id
        end
        File.write(state_file, state.to_yaml)
      end
    end

    def update_project_status(status)
      @mutex.synchronize do
        state_file = File.join(File.expand_path(@output_path), ".state.yaml")
        state = YAML.load_file(state_file)
        state["status"] = status
        File.write(state_file, state.to_yaml)
      end
    end
  end
end
