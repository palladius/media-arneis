# Arneis::VideoProject - Core orchestration for video media generation.
# Handles hydration, validation, and execution of a media project plan.
# Refurbished for hierarchical subfolders (video/sceneX/, marketing/).

require "yaml"
require "fileutils"
require "rainbow"
require "json"
require "time"
require "open3"

module Arneis
  class VideoProject
    attr_reader :project_title, :scenes, :output_path, :data, :metadata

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
          feedback_text = latest_feedback_for(state_scene)
          if feedback_text
            puts Rainbow("  💬 [FEEDBACK] Applying director feedback to Scene #{scene["scene"]}: #{feedback_text}").cyan
            prompt_request += "\n\nCRITICAL DIRECTOR FEEDBACK (MUST APPLY): #{feedback_text}"
          end

          enhance_instruction = "You are an expert video prompt engineer for Veo. Rewrite the scene into ONE single, vivid, cinematic video prompt (max ~120 words). " \
            "NEVER name copyrighted characters, celebrities, real people, films or brands (e.g. Spider-Man, Mr. Bean, Tom Cruise, James Bond, Mission Impossible): " \
            "describe them generically instead (e.g. 'a masked acrobatic hero in a red-and-blue suit', 'a clumsy deadpan comedian in a tweed jacket'). " \
            "Output ONLY that prompt: no options, no headings, no markdown, no preamble."
          enhancement = gemini_generator.generate(prompt_request, system_instruction: enhance_instruction)
          enhanced_prompt = enhancement[:content]
          File.write(File.join(scene_dir, "prompt.txt"), enhanced_prompt)

          res = veo_generator.generate(enhanced_prompt, veo_output, asset_id: "Scene#{scene["scene"]}.video", async: true, model: selected_model(:video))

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
      update_project_status(final_project_status)
    end

    def remux!(dryrun: false)
      puts Rainbow("🎬 [MONTAGE] Assembling final movie via deterministic ffmpeg...").magenta
      update_task_status("montage", "in_progress")

      final_video_output = primary_artifact
      ordered_scenes = persisted_scenes
      video_files = ordered_scenes.map { |s| File.join(@output_path, "video", "scene_#{s["scene"]}", "video.mp4") }
      audio_file = File.join(@output_path, "audio", "background_music.wav")
      has_audio = File.exist?(audio_file) && !File.exist?("#{audio_file}.mock")

      list_file = File.join(@output_path, "input.txt")
      File.open(list_file, "w") do |f|
        video_files.each { |path| f.puts "file '#{File.expand_path(path).gsub("'", "'\\\\''")}'" }
      end

      cmd_args = if has_audio
        ["ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", list_file, "-i", audio_file, "-c:v", "copy", "-c:a", "aac", "-shortest", final_video_output]
      else
        ["ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", list_file, "-c", "copy", final_video_output]
      end

      if dryrun || !Config.no_mock?
        label = dryrun ? "DRYRUN" : "MOCK"
        puts Rainbow("  🤡 [#{label}] Mocking FFMPEG Montage: #{cmd_args.join(" ")}").yellow
        File.write("#{final_video_output}.mock", "MOCK_VIDEO_MONTAGE: #{cmd_args.join(" ")}")
        update_task_status("montage", "done")
        return {success: true, mocked: true, output: final_video_output}
      end

      existing_videos = video_files.select { |p| File.exist?(p) }
      if existing_videos.empty?
        update_task_status("montage", "failed")
        return {success: false, error: "No scene video files found to remux"}
      end

      puts "  💻 Executing: #{cmd_args.join(" ")}"
      _stdout, stderr, status = Open3.capture3(*cmd_args)
      unless status.success?
        puts Rainbow("  ⚠️  Stream-copy concat failed, retrying with H.264 re-encode...").yellow
        fallback_args = if has_audio
          ["ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", list_file, "-i", audio_file, "-c:v", "libx264", "-pix_fmt", "yuv420p", "-c:a", "aac", "-shortest", final_video_output]
        else
          ["ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", list_file, "-c:v", "libx264", "-pix_fmt", "yuv420p", final_video_output]
        end
        _stdout, stderr, status = Open3.capture3(*fallback_args)
      end

      if status.success?
        update_task_status("montage", "done")
        puts Rainbow("  ✅ [MONTAGE] Saved to #{final_video_output}").green
        {success: true, output: final_video_output}
      else
        update_task_status("montage", "failed")
        puts Rainbow("  ❌ [MONTAGE] ffmpeg failed: #{stderr.lines.last(3).join}").red
        {success: false, error: stderr.lines.last(5).join}
      end
    ensure
      FileUtils.rm(list_file) if defined?(list_file) && list_file && File.exist?(list_file)
    end

    def primary_artifact
      output_filename = @data["output_filename"] || "final_video.mp4"
      File.join(@output_path, output_filename)
    end

    private

    def persisted_scenes
      state_file = File.join(File.expand_path(@output_path), ".state.yaml")
      return @scenes unless File.exist?(state_file)

      state = YAML.load_file(state_file)
      state["scenes"].is_a?(Array) && !state["scenes"].empty? ? state["scenes"] : @scenes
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

    def validate_scene(scene, veo_output)
      puts "  🛡️  Validating scene #{scene["scene"]} artifact..."
      v_result = Validator.validate_and_rename!(veo_output, :video)
      if v_result[:success]
        update_scene_status(scene["scene"], "verified")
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
