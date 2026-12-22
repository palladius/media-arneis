# Arneis::Cli - Implementation of the arnectl command-line interface.

require "thor"
require "rainbow"
require "yaml"
require "json"
require "fileutils"
require "time"
require "rbconfig"

module Arneis
  class CharactersCli < Thor; end

  class Cli < Thor
    class_option :async, type: :boolean, default: true, desc: "Run media generation asynchronously using Fibers"
    class_option :media_folder, type: :string, aliases: "-f", desc: "Explicitly set the media folder"
    class_option :eval, type: :boolean, default: true, desc: "Enable evaluations"

    def initialize(*args)
      super
      Config.load!
    end

    desc "version", "Show arnectl version"
    def version
      puts "arnectl version #{Arneis::VERSION} 🍷"
    end

    desc "characters SUBCOMMAND ...ARGS", "Manage characters"
    subcommand "characters", CharactersCli

    desc "apply YAML_PATH", "Initialize and start a media project from a YAML specification"
    method_option :dryrun, type: :boolean, aliases: "-n", desc: "Validate YAML and dependencies without executing"
    method_option :output, type: :string, aliases: "-o", desc: "Custom output folder (defaults to timestamped)"
    method_option :force_clean, type: :boolean, default: false, desc: "Force a clean run by deleting the output directory if it exists"
    method_option :verify, type: :boolean, default: false, desc: "Enable multimodal E2E verification of generated artifacts"
    method_option :open, type: :boolean, default: false, desc: "Open the primary artifact after generation"
    def apply(yaml_path)
      if %w[--help -h].include?(yaml_path)
        help("apply")
        return
      end
      puts Rainbow("🎨 Applying #{yaml_path}...").green

      Config.dryrun = options[:dryrun]
      output_path = options[:media_folder] || options[:output] || "out/#{Time.now.strftime("%Y%m%d_%H%M%S")}_#{File.basename(yaml_path, ".*")}"
      if options[:force_clean] && Dir.exist?(output_path)
        puts Rainbow("  🔥 Deleting existing output directory due to --force flag: #{output_path}").yellow
        FileUtils.rm_rf(output_path)
      end

      project = Arneis.load_project(yaml_path)
      project.initialize_output(output_path)
      puts Rainbow("🚀 Project initialized at #{output_path}").blue

      puts Rainbow("⚙️ Starting orchestration...").magenta
      eval_flag = Config.eval_enabled?(options)
      project.process(async: options[:async], verify: options[:verify], dryrun: options[:dryrun], eval: eval_flag)
      puts Rainbow("✅ Generation complete!").green

      if options[:open] && !options[:dryrun]
        open_file(project.primary_artifact)
      end
    end

    desc "generate KIND", "Generate a media project on the fly"
    method_option :characters, type: :string, aliases: "-c", desc: "Comma-separated character IDs"
    method_option :prompt, type: :string, aliases: "-p", desc: "Prompt for the generation"
    method_option :aspect_ratio, type: :string, default: "1:1", desc: "Aspect ratio (1:1, 4:3, 3:4, 16:9, 9:16)"
    method_option :title, type: :string, desc: "Project title"
    method_option :dryrun, type: :boolean, aliases: "-n", desc: "Validate without executing"
    method_option :verify, type: :boolean, default: false, desc: "Enable verification"
    method_option :open, type: :boolean, default: false, desc: "Open the primary artifact after generation"
    method_option :retry, type: :string, desc: "Retry a previous run with evaluation feedback"
    method_option :topic, type: :string, aliases: "-t", desc: "Topic for PowerColon ideation"
    method_option :slides, type: :numeric, default: 5, desc: "Number of slides for PowerColon"
    method_option :fun, type: :boolean, default: false, desc: "Make PowerColon presentation fun"
    def generate(kind)
      puts Rainbow("🚀 Generating #{kind} ad-hoc...").green

      eval_flag = options[:eval].nil? || !!options[:eval]
      verify_flag = eval_flag ? true : (options[:verify] || false)
      self.options = options.merge(verify: verify_flag, eval: eval_flag)

      if options[:retry]
        run_id = options[:retry]
        folder_path = run_id
        unless Dir.exist?(folder_path)
          folder_path = File.join("out", run_id)
        end
        unless Dir.exist?(folder_path)
          raise "Run directory not found: #{run_id}"
        end

        feedback = FeedbackLoader.load(folder_path)
        yamls = Dir.glob(File.join(folder_path, "*.yaml")).reject { |f| File.basename(f) == ".state.yaml" }
        if yamls.empty?
          raise "No specification YAML found in run directory: #{folder_path}"
        end
        original_spec_path = yamls.first
        spec_data = YAML.load_file(original_spec_path)

        spec_data["spec"] ||= {}
        spec_data["spec"]["feedback"] = feedback.transform_keys(&:to_s)

        temp_yaml = "tmp_retry_#{Time.now.to_i}.yaml"
        File.write(temp_yaml, spec_data.to_yaml)
        begin
          apply(temp_yaml)
        ensure
          FileUtils.rm(temp_yaml) if File.exist?(temp_yaml)
        end
        return
      end

      if kind == "PowerColon" && options[:topic]
        # 1. Ideation / Drafting Phase
        topic = options[:topic]
        num_slides = options[:slides] || 5
        is_fun = options[:fun]

        puts Rainbow("🧠 [GEMINI] Ideating slide deck on: '#{topic}' (#{num_slides} slides, fun: #{is_fun})...").magenta

        gemini = Generator::Gemini.new
        prompt = <<-PROMPT
        You are an expert presentation designer. Create a slide deck outline on the topic: "#{topic}" with exactly #{num_slides} slides.
        The tone should be #{is_fun ? "fun, humorous, and engaging" : "professional and informative"}.
        
        For each slide, specify:
        1. Title
        2. Style (must be one of: 'title_slide', 'chapter', 'default', 'left_image')
        3. Markdown content (bullet points, etc.)
        4. Optional image details (prompt, aspect_ratio e.g. 3:4 if style is left_image)

        Output the response strictly as a JSON object of this structure (raw JSON text, NO markdown formatting block around it):
        {
          "presentation_title": "Openclaw vs Hermes",
          "slides": [
            {
              "style": "title_slide",
              "title": "Openclaw vs Hermes",
              "content": "An architectural showdown"
            },
            {
              "style": "left_image",
              "title": "Architecture Comparison",
              "content": "- Openclaw is agentic\\n- Hermes is message-driven",
              "image": {
                "prompt": "A mechanical lobster next to a messenger god",
                "aspect_ratio": "3:4"
              }
            }
          ]
        }
        PROMPT

        resp = gemini.generate(prompt)
        # Parse JSON
        clean_content = resp[:content].gsub("```json", "").gsub("```", "").strip
        begin
          idea = JSON.parse(clean_content)
        rescue => e
          puts Rainbow("❌ Failed to parse Gemini ideation response: #{e.message}").red
          puts clean_content
          return
        end

        # Create topic slug
        topic_slug = topic.downcase.gsub(/[^a-z0-9]+/, "_").gsub(/(^_+|_+$)/, "")
        slides_dir = "data/presentations/slides/#{topic_slug}"
        FileUtils.mkdir_p(slides_dir)

        yaml_slides = []
        idea["slides"].each_with_index do |slide, idx|
          slide_file_name = "slide_#{sprintf("%02d", idx + 1)}.md"
          slide_file_path = File.join(slides_dir, slide_file_name)

          # Write slide markdown
          markdown = "# #{slide["title"]}\n#{slide["content"]}"
          File.write(slide_file_path, markdown)

          slide_entry = {
            "file" => slide_file_path,
            "style" => slide["style"]
          }
          if slide["image"]
            slide_entry["image"] = {
              "filename" => "slide_#{sprintf("%02d", idx + 1)}_illustration.png",
              "aspect_ratio" => slide["image"]["aspect_ratio"] || "3:4",
              "prompt" => slide["image"]["prompt"]
            }
          end
          yaml_slides << slide_entry
        end

        yaml_data = {
          "apiVersion" => "media-arneis.palladius.it/v1",
          "kind" => "PowerColon",
          "metadata" => {
            "name" => topic_slug,
            "template" => "PowerColon"
          },
          "spec" => {
            "presentation_title" => idea["presentation_title"] || topic,
            "slides" => yaml_slides
          }
        }

        yaml_path = "data/presentations/#{topic_slug}.yaml"
        FileUtils.mkdir_p("data/presentations")
        File.write(yaml_path, yaml_data.to_yaml)

        puts Rainbow("✨ Ideated slides drafted!").green
        puts "  - YAML config: #{yaml_path}"
        puts "  - Slide files in: #{slides_dir}/"
        puts "\nPress enter to compile this presentation (or Ctrl+C to cancel and edit draft first):"

        # In test / non-interactive mode, we proceed automatically
        unless ENV["RSPEC_RUNNING"]
          $stdin.gets
        end

        apply(yaml_path)
        return
      end

      # Create a temporary YAML to reuse existing hydration/validation logic
      temp_yaml = "tmp_adhoc_#{Time.now.to_i}.yaml"
      data = {
        "apiVersion" => "media-arneis.palladius.it/v1",
        "kind" => kind,
        "metadata" => {"name" => "adhoc-gen", "template" => kind},
        "spec" => {
          "project_title" => options[:title] || "Ad-hoc #{kind}",
          "characters" => (options[:characters] || "").split(","),
          "prompt" => options[:prompt],
          "aspect_ratio" => options[:aspect_ratio]
        }
      }
      File.write(temp_yaml, data.to_yaml)

      begin
        apply(temp_yaml)
      ensure
        FileUtils.rm(temp_yaml) if File.exist?(temp_yaml)
      end
    end

    desc "feedback [FOLDER_PATH] -p, --prompt=PROMPT", "Provide natural language feedback on a specific asset"
    method_option :prompt, type: :string, required: true, aliases: "-p", desc: "Your feedback"
    method_option :target, type: :string, aliases: "-t", desc: "Explicit target asset ID (e.g., scene_2, page_1, background_music)"
    method_option :force, type: :boolean, default: false, desc: "Override lock protection on approved assets"
    def feedback(folder_path = nil)
      folder_path = begin
        resolve_media_folder([folder_path], options)
      rescue
        nil
      end
      folder_path ||= Dir.glob("out/*/").select { |f| File.exist?(File.join(f, ".state.yaml")) }.max_by { |f| File.mtime(f) }

      if folder_path.nil?
        puts Rainbow("❌ No project folders found. Specify one or set ARNEIS_FOLDER.").red
        return
      end

      puts Rainbow("💬 Processing feedback for #{folder_path}...").cyan

      state_file = File.join(folder_path, ".state.yaml")
      state = YAML.load_file(state_file)
      items = state["scenes"] || state["pages"] || []

      # 1. Identify which asset the user is talking about (explicit --target skips LLM call)
      target_id = options[:target]&.strip
      if target_id.nil? || target_id.empty?
        puts "  🧠 Gemini identifying target asset..."

        asset_list = items.map { |i| "ID: #{state["scenes"] ? "scene_#{i["scene"]}" : "page_#{i["page"]}"}, Description: #{i["description"]}" }
        asset_list << "ID: background_music, Description: Background music for the project"

        gemini = Generator::Gemini.new
        id_prompt = "Based on the user feedback: '#{options[:prompt]}', identify which Asset ID they are referring to from this list:
      #{asset_list.join("\n")}

      Output ONLY the Asset ID (e.g., 'scene_1' or 'background_music'). If unclear, output 'unknown'."

        id_resp = gemini.generate(id_prompt)
        target_id = id_resp[:content].strip.gsub(/['"]/, "")
      end

      if target_id == "unknown" || target_id.empty?
        puts Rainbow("  🤔 Gemini couldn't identify the target asset. Please be more specific.").yellow
        return
      end

      puts Rainbow("  🎯 Target identified: #{target_id}").green

      # Check lock protection
      target_obj = if target_id == "background_music"
        state["background_music"]
      else
        num = target_id.split("_").last.to_i
        items.find { |i| (i["scene"] || i["page"]) == num }
      end

      if target_obj && target_obj["locked"] && !options[:force]
        puts Rainbow("  🔒 Target #{target_id} is locked/approved. Unlock it first or pass --force.").yellow
        return
      end

      # 2. Archive to .trash/<timestamp>/<target_id>/
      ts = Time.now.strftime("%Y%m%d_%H%M%S")
      trash_dir = File.join(folder_path, ".trash", "#{ts}_#{target_id}")
      FileUtils.mkdir_p(trash_dir)

      # Identify file paths to trash
      to_trash = []
      if target_id == "background_music"
        to_trash << File.join(folder_path, "audio", "background_music.wav")
        to_trash << File.join(folder_path, "audio", "background_music.wav.asset.json")
        to_trash << File.join(folder_path, "audio", "background_music.wav.mock")
      elsif target_id.start_with?("scene_")
        num = target_id.split("_").last
        to_trash << File.join(folder_path, "video", "scene_#{num}", "video.mp4")
        to_trash << File.join(folder_path, "video", "scene_#{num}", "video.mp4.asset.json")
        to_trash << File.join(folder_path, "video", "scene_#{num}", "video.mp4.mock")
        to_trash << File.join(folder_path, "video", "scene_#{num}", "prompt.txt")
      elsif target_id.start_with?("page_")
        num = target_id.split("_").last
        to_trash << File.join(folder_path, "pages", "page_#{num}", "illustration.png")
        to_trash << File.join(folder_path, "pages", "page_#{num}", "illustration.png.asset.json")
        to_trash << File.join(folder_path, "pages", "page_#{num}", "illustration.png.mock")
        to_trash << File.join(folder_path, "pages", "page_#{num}", "story_text.txt")
        to_trash << File.join(folder_path, "pages", "page_#{num}", "prompt.txt")
      end

      to_trash.each do |f|
        if File.exist?(f)
          puts "  🗑️  Trashing #{File.basename(f)}..."
          FileUtils.mv(f, File.join(trash_dir, File.basename(f)))
        end
      end

      # 3. Update .state.yaml (record feedback + append blog-style feedback_history)
      history_entry = {"ts" => Time.now.iso8601, "text" => options[:prompt]}
      if target_id == "background_music"
        state["background_music"] ||= {}
        state["background_music"]["status"] = "pending"
        state["background_music"]["feedback"] = options[:prompt]
        state["background_music"]["feedback_history"] ||= []
        state["background_music"]["feedback_history"] << history_entry
      elsif target_obj
        target_obj["status"] = "pending"
        target_obj["feedback"] = options[:prompt]
        target_obj["feedback_history"] ||= []
        target_obj["feedback_history"] << history_entry
      end

      # Reset downstream assembly tasks
      state["montage"]["status"] = "pending" if state["montage"].is_a?(Hash)
      state["post_production_gif"]["status"] = "pending" if state["post_production_gif"].is_a?(Hash)
      state["final_story_assembly"]["status"] = "pending" if state["final_story_assembly"].is_a?(Hash)
      state.each do |k, v|
        v["status"] = "pending" if k.start_with?("final_audio_") && v.is_a?(Hash)
      end
      state["status"] = "in_progress"

      File.write(state_file, state.to_yaml)

      puts Rainbow("✅ Feedback recorded. Target #{target_id} reset to pending.").green
      puts Rainbow("🚀 Run 'just arnectl resume #{folder_path}' to re-generate with feedback.").blue
    end

    desc "status [FOLDER_PATH]", "Show real-time status of a media project"
    def status(folder_path = nil)
      folder_path = begin
        resolve_media_folder([folder_path], options)
      rescue
        nil
      end
      folder_path ||= Dir.glob("out/*/").select { |f| File.exist?(File.join(f, ".state.yaml")) }.max_by { |f| File.mtime(f) }

      if folder_path.nil?
        puts Rainbow("❌ No project folders found. Specify one or set ARNEIS_FOLDER.").red
        return
      end

      puts Rainbow("🔍 Checking status of ").yellow + Rainbow(folder_path).cyan
      state_file = File.join(folder_path, ".state.yaml")
      unless File.exist?(state_file)
        puts Rainbow("❌ No state file found in #{folder_path}").red
        return
      end

      state = YAML.load_file(state_file)
      title = state["project_title"] || state["story_title"] || File.basename(folder_path)
      puts "Project: #{Rainbow(title).yellow}"
      puts "Status: #{status_emoji(state["status"])} #{state["status"]} | Auth: #{Config.auth_method_emoji}"

      items = state["scenes"] || state["pages"] || []
      total_cost = 0.0
      has_low_scores = false

      items.each do |item|
        num = item["scene"] || item["page"]
        kind_label = state["scenes"] ? "Scene #{num}" : "Page #{num}"
        item_dir = state["scenes"] ? "video/scene_#{num}" : "pages/page_#{num}"
        artifact_name = state["scenes"] ? "video.mp4" : "illustration.png"
        asset_json = File.join(folder_path, item_dir, "#{artifact_name}.asset.json")

        score_str = ""
        if File.exist?(asset_json)
          asset_data = JSON.parse(File.read(asset_json))
          total_cost += asset_data["cost_usd"].to_f
          char_evals = asset_data.keys.select { |k| k.start_with?("eval_") }
          min_score = char_evals.map { |k| asset_data.dig(k, "score") }.compact.min
          if min_score
            score_str = " | Eval: #{min_score}/10"
            has_low_scores = true if min_score <= 6
          end
        end

        flags = []
        flags << "👍" if item["approved"]
        flags << "🔒" if item["locked"]
        flag_str = flags.empty? ? "" : " #{flags.join}"
        puts "  #{status_emoji(item["status"])} #{kind_label} (#{item["status"]})#{flag_str}#{score_str}"
      end

      if state["background_music"].is_a?(Hash)
        puts "  #{status_emoji(state["background_music"]["status"])} Background Music (#{state["background_music"]["status"]})"
      end
      if state["montage"].is_a?(Hash)
        puts "  #{status_emoji(state["montage"]["status"])} Montage (#{state["montage"]["status"]})"
      end
      puts format("  💰 Estimated Cost: $%.2f", total_cost) if total_cost > 0

      puts ""
      if has_low_scores
        puts "💡 Hint: Use 'arnectl redo #{folder_path} --threshold 6' to reset tasks with low evaluation scores."
      else
        puts "💡 Hint: Use 'arnectl redo' to reset tasks with low evaluation scores."
      end
    end

    desc "resume [FOLDER_PATH]", "Resume a media project from its state file"
    method_option :force, type: :boolean, aliases: "-f", desc: "Force retry of failed or mocked tasks"
    def resume(folder_path = nil)
      folder_path = begin
        resolve_media_folder([folder_path], options)
      rescue
        nil
      end
      folder_path ||= Dir.glob("out/*/").select { |f| File.exist?(File.join(f, ".state.yaml")) }.max_by { |f| File.mtime(f) }

      if folder_path.nil?
        puts Rainbow("❌ No project folders found. Specify one or set ARNEIS_FOLDER.").red
        return
      end

      puts Rainbow("🚀 Resuming #{folder_path}...").green

      state_file = File.join(folder_path, ".state.yaml")
      if options[:force]
        puts Rainbow("  🔥 Force flag detected. Resetting non-done tasks...").yellow
        state = YAML.load_file(state_file)

        # Handle VideoProject (scenes), KidsStory (pages), and PowerColon (slides)
        items = state["scenes"] || state["pages"] || state["slides"] || []

        items.each_with_index do |item, idx|
          if state["slides"]
            has_image = item["style"] == "left_image" || item["image"]
            if has_image
              target_filename = item.dig("image", "filename") || "slide_#{sprintf("%02d", idx + 1)}_illustration.png"
              artifact_file = File.join(folder_path, "assets", target_filename)
              if %w[failed done_with_warnings in_progress].include?(item["status"]) || !File.exist?(artifact_file) || File.exist?("#{artifact_file}.mock")
                item["status"] = "pending"
              end
            elsif %w[failed done_with_warnings in_progress].include?(item["status"])
              item["status"] = "pending"
            end
          else
            num = item["scene"] || item["page"]
            item_dir = state["scenes"] ? "video/scene_#{num}" : "pages/page_#{num}"
            artifact_name = state["scenes"] ? "video.mp4" : "illustration.png"
            artifact_file = File.join(folder_path, item_dir, artifact_name)

            if %w[failed done_with_warnings in_progress].include?(item["status"]) || !File.exist?(artifact_file) || File.exist?("#{artifact_file}.mock")
              item["status"] = "pending"
            end
          end
        end
        if state["background_music"]
          music_file = File.join(folder_path, "audio", "background_music.wav")
          if %w[failed in_progress].include?(state["background_music"]["status"]) || !File.exist?(music_file) || File.exist?("#{music_file}.mock")
            state["background_music"]["status"] = "pending"
          end
        end
        # Also reset project-level tasks
        state.each do |key, value|
          next if %w[pages scenes slides status project_title story_title presentation_title character_id story_audio metadata].include?(key)
          next unless value.is_a?(Hash) && value["status"]
          if %w[failed in_progress].include?(value["status"])
            value["status"] = "pending"
          end
        end
        File.write(state_file, state.to_yaml)
      end

      yaml_files = Dir.glob(File.join(folder_path, "*.yaml"))
      if yaml_files.empty?
        puts Rainbow("❌ No YAML found in #{folder_path} to resume from").red
        return
      end

      project = Arneis.load_project(yaml_files.first)
      project.instance_variable_set(:@output_path, folder_path)

      puts Rainbow("⚙️ Resuming orchestration...").magenta
      project.process(async: options[:async])
      puts Rainbow("✅ Resume complete!").green
    end

    desc "remux [FOLDER_PATH]", "Re-assemble final montage deterministically using current scene order ($0 AI cost)"
    def remux(folder_path = nil)
      folder_path = begin
        resolve_media_folder([folder_path], options)
      rescue
        nil
      end
      folder_path ||= Dir.glob("out/*/").select { |f| File.exist?(File.join(f, ".state.yaml")) }.max_by { |f| File.mtime(f) }

      if folder_path.nil?
        puts Rainbow("❌ No project folders found. Specify one or set ARNEIS_FOLDER.").red
        return
      end

      yaml_files = Dir.glob(File.join(folder_path, "*.yaml")).reject { |f| File.basename(f) == ".state.yaml" }
      if yaml_files.empty?
        puts Rainbow("❌ No YAML found in #{folder_path} to remux from").red
        return
      end

      project = Arneis.load_project(yaml_files.first)
      project.instance_variable_set(:@output_path, folder_path)
      if project.respond_to?(:remux!)
        res = project.remux!(dryrun: Config.dryrun?)
        if res[:success]
          puts Rainbow("✅ Remux complete: #{res[:output]}").green
        else
          puts Rainbow("❌ Remux failed: #{res[:error]}").red
        end
      else
        puts Rainbow("⚠️ Project kind #{project.class} does not support remux!").yellow
      end
    end

    desc "critics FOLDER_PATH", "Adversarial critic loop: Jean-Luc plot score, then per-clip Mamma/graphics critics with regeneration"
    method_option :max_rounds, type: :numeric, default: 10, desc: "Max Veo takes per scene (budget)"
    method_option :generate, type: :boolean, default: false, desc: "Run arnectl resume first and regenerate failing clips"
    def critics(folder_path)
      unless File.exist?(File.join(folder_path.to_s, ".state.yaml"))
        puts Rainbow("❌ #{folder_path} is not an Arneis project folder (.state.yaml missing)").red
        exit 1
      end

      require_relative "critic_loop"
      report = CriticLoop.new(folder_path, max_rounds: options[:max_rounds], generate: options[:generate]).run
      exit((report["status"] == "accepted") ? 0 : 2)
    end

    desc "serve", "Launch Arneis Studio local web UI (Sinatra + Puma + SSE)"
    method_option :port, type: :numeric, default: 4567, aliases: "-p", desc: "Port to listen on"
    method_option :host, type: :string, default: "127.0.0.1", desc: "Bind host"
    method_option :out_dir, type: :string, default: "out", desc: "Directory containing media project outputs"
    method_option :open, type: :boolean, default: false, desc: "Open browser automatically"
    def serve
      require_relative "web/server"
      url = "http://#{options[:host]}:#{options[:port]}"
      puts Rainbow("🍷 Starting Arneis Studio v#{Arneis::VERSION} at #{url} (out_dir: #{options[:out_dir]})").green.bold
      Arneis::Web::Server.set(:out_dir, File.expand_path(options[:out_dir]))
      Arneis::Web::Server.set(:bind, options[:host])
      Arneis::Web::Server.set(:port, options[:port])
      if options[:open]
        Thread.new do
          sleep 1
          open_file(url)
        end
      end
      Arneis::Web::Server.run!
    end

    desc "redo [FOLDER_PATH]", "Automatically reset and retry tasks with scores below the threshold"
    method_option :threshold, type: :numeric, default: 6, desc: "Score threshold (1-10) below which a task is redone"
    def redo(folder_path = nil)
      folder_path = begin
        resolve_media_folder([folder_path], options)
      rescue
        nil
      end
      folder_path ||= Dir.glob("out/*/").select { |f| File.exist?(File.join(f, ".state.yaml")) }.max_by { |f| File.mtime(f) }

      if folder_path.nil?
        puts Rainbow("❌ No project folders found. Specify one or set ARNEIS_FOLDER.").red
        return
      end

      puts Rainbow("🔄 Redoing tasks in #{folder_path} with score <= #{options[:threshold]}...").cyan

      state_file = File.join(folder_path, ".state.yaml")
      state = YAML.load_file(state_file)
      items = state["scenes"] || state["pages"] || []

      reset_count = 0

      items.each do |item|
        num = item["scene"] || item["page"]
        item_dir = state["scenes"] ? "video/scene_#{num}" : "pages/page_#{num}"
        artifact_name = state["scenes"] ? "video.mp4" : "illustration.png"
        artifact_file = File.join(folder_path, item_dir, artifact_name)
        asset_json = "#{artifact_file}.asset.json"

        if File.exist?(asset_json)
          asset_data = ::JSON.parse(File.read(asset_json))
          char_evals = asset_data.keys.select { |k| k.start_with?("eval_") }
          score = char_evals.map { |k| asset_data.dig(k, "score") }.compact.min || 10
          if score <= options[:threshold]
            puts Rainbow("  🎯 Resetting Task #{num} (Score: #{score})").yellow

            trash_dir = File.join(folder_path, ".trash", "redo_#{Time.now.strftime("%Y%m%d_%H%M%S")}")
            FileUtils.mkdir_p(trash_dir)

            [artifact_file, asset_json, "#{artifact_file}.mock"].each do |f|
              if File.exist?(f)
                FileUtils.mv(f, File.join(trash_dir, File.basename(f)))
              end
            end

            item["status"] = "pending"
            reset_count += 1
          end
        end
      end

      if reset_count > 0
        state["status"] = "in_progress"
        File.write(state_file, state.to_yaml)
        puts Rainbow("✅ #{reset_count} tasks reset. Resuming...").green
        invoke :resume, [folder_path]
      else
        puts Rainbow("🙌 No tasks found below the threshold. Everything looks good!").green
      end
    end

    desc "cleanup", "Archive projects with zero real media"
    method_option :dryrun, type: :boolean, aliases: "-n", desc: "Show what would be archived without performing actions"
    def cleanup
      dry_run = options[:dryrun]
      action_word = dry_run ? "Would archive" : "Archiving"
      puts Rainbow("🧹 Scanning out/ for junk projects...").cyan
      puts "Dry-run: #{dry_run ? "ENABLED" : "DISABLED"}"

      subfolders = Dir.glob("out/*").select { |f| File.directory?(f) }
      archived_count = 0

      trash_base = "out/.trash"
      trash_dir = File.join(trash_base, Time.now.strftime("%Y%m%d_%H%M%S"))

      subfolders.each do |path|
        dir_name = File.basename(path)
        # Exclude special/control folders
        next if %w[archived best-of .trash].include?(dir_name)
        next if dir_name.start_with?(".")

        # Check if project has real media files recursively
        media_files = Dir.glob(File.join(path, "**", "*.{mp4,mov,avi,mkv,webm,png,jpg,jpeg,webp,gif,wav,mp3}"))
        real_media = media_files.reject { |f| File.exist?("#{f}.mock") || File.exist?("#{f}.NOT_GOOD") }

        if real_media.empty?
          puts "  📦 #{action_word} project with ZERO real media: #{path}"
          archived_count += 1
          next if dry_run

          begin
            FileUtils.mkdir_p(trash_dir) unless Dir.exist?(trash_dir)
            FileUtils.mv(path, File.join(trash_dir, dir_name))
          rescue => e
            puts Rainbow("    ⚠️  Failed to move #{path}: #{e.message}").yellow
          end
        end
      end

      result_word = dry_run ? "Would archive" : "Archived"
      puts Rainbow("✅ Cleanup complete. #{result_word} #{archived_count} junk projects.").green
    end

    desc "check-fake-media [FOLDER_PATH]", "Rigorously verify all media files in a project or all projects"
    def check_fake_media(folder_path = nil)
      folder_path = begin
        resolve_media_folder([folder_path], options)
      rescue
        "out"
      end
      search_path = folder_path ? File.join(folder_path, "**", "*.{mp4,mov,avi,mkv,webm,png,jpg,jpeg,webp,gif,wav,mp3}") : "out/**/*.{mp4,mov,avi,mkv,webm,png,jpg,jpeg,webp,gif,wav,mp3}"
      puts Rainbow("🛡️  Rigorously checking media artifacts in #{search_path}...").cyan.bold

      files = Dir.glob(search_path).reject do |f|
        f.include?(".mock") || f.include?(".NOT_GOOD") || f.include?("archived/") || f.include?(".trash/")
      end

      if files.empty?
        puts "No media files found to check."
        return
      end

      found_fakes = 0
      files.each do |file|
        ext = File.extname(file).downcase
        type = if %w[.mp4 .mov .avi .mkv .webm].include?(ext)
          :video
        elsif %w[.png .jpg .jpeg .webp .gif].include?(ext)
          :image
        elsif %w[.wav .mp3].include?(ext)
          :audio
        else
          next
        end

        result = Validator.validate_and_rename!(file, type)
        if result[:success]
          puts "  ✅ #{file}: #{Rainbow("REAL").green} (#{result[:info]})"
        else
          puts "  ❌ #{file}: #{Rainbow("FAKE").red} (#{result[:info]}) -> Renamed to .NOT_GOOD"
          found_fakes += 1
        end
      end

      if found_fakes > 0
        puts Rainbow("\n⚠️  Found and neutralized #{found_fakes} fake media files!").yellow.bold
      else
        puts Rainbow("\n✨ All checked media files are genuine.").green.bold
      end
    end

    no_commands do
      def open_file(path)
        return unless File.exist?(path)
        puts Rainbow("📂 Opening #{path}...").cyan
        case RbConfig::CONFIG["host_os"]
        when /mswin|mingw|cygwin/
          system "start #{path}"
        when /darwin/
          system "open #{path}"
        when /linux|bsd/
          system "xdg-open #{path}"
        end
      end

      def resolve_media_folder(args = [], options = {})
        folder = options["media_folder"] || args.first || ENV["ARNEIS_FOLDER"]
        raise "No media folder specified." if folder.nil? || folder.empty?
        folder
      end

      def status_emoji(status)
        case status
        when "verified" then "⚖️ "
        when "done" then "🟢"
        when "done_with_warnings" then "😟"
        when "polling" then "🔵"
        when "in_progress" then "🟡"
        when "pending" then "⚪"
        when "failed" then "🔴"
        when "initialized" then "🚀"
        else "❓"
        end
      end
    end

    def self.exit_on_failure?
      true
    end
  end
end
