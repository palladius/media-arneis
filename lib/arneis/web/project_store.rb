# frozen_string_literal: true

require "yaml"
require "json"
require "fileutils"
require "time"
require "open3"

module Arneis
  module Web
    # Filesystem-backed store reading & mutating out/<project_id>/.state.yaml and .trash/.
    class ProjectStore
      attr_reader :out_dir

      def initialize(out_dir)
        @out_dir = File.expand_path(out_dir)
        @mutex = Mutex.new
        @duration_cache = {} # abs_path => [mtime_f, size, duration_or_nil]
        @duration_mutex = Mutex.new
      end

      def safe_project_dir(project_id)
        return nil if project_id.nil? || project_id.empty?
        return nil if project_id.include?("..") || project_id.include?("/") || project_id.include?("\\")

        dir = File.expand_path(File.join(@out_dir, project_id))
        return nil unless dir.start_with?("#{@out_dir}/") && Dir.exist?(dir)

        dir
      end

      def safe_media_path(project_id, rel_path)
        proj_dir = safe_project_dir(project_id)
        return nil unless proj_dir
        return nil if rel_path.nil? || rel_path.empty? || rel_path.include?("..")

        full = File.expand_path(File.join(proj_dir, rel_path))
        return nil unless full.start_with?("#{proj_dir}/") && File.file?(full)

        full
      end

      def list_projects
        return [] unless Dir.exist?(@out_dir)

        Dir.children(@out_dir).sort.reverse.filter_map do |entry|
          next if entry.start_with?(".") || %w[archived best-of].include?(entry)

          dir = File.join(@out_dir, entry)
          state_file = File.join(dir, ".state.yaml")
          next unless Dir.exist?(dir) && File.exist?(state_file)

          summarize_project(entry, dir, state_file)
        end
      end

      def get_project(project_id)
        dir = safe_project_dir(project_id)
        return nil unless dir

        state_file = File.join(dir, ".state.yaml")
        return nil unless File.exist?(state_file)

        state = YAML.load_file(state_file)
        expire_eta_cache_if_old
        kind = detect_kind(dir, state)
        assets = build_assets(project_id, dir, state, kind)
        total_cost = assets.sum { |a| a[:cost_usd].to_f }.round(4)

        primary_rel = detect_primary_media(dir, state, kind)
        montage_state = state["montage"] || state["final_story_assembly"]
        needs_remux = montage_state.is_a?(Hash) && montage_state["status"] == "pending"

        {
          id: project_id,
          title: state["project_title"] || state["story_title"] || state["presentation_title"] || project_id,
          kind: kind,
          status: state["status"] || "unknown",
          updated_at: File.mtime(state_file).iso8601,
          total_cost_usd: total_cost,
          needs_remux: needs_remux,
          primary_media_url: primary_rel ? "/media/#{project_id}/#{primary_rel}?v=#{File.mtime(File.join(dir, primary_rel)).to_i}" : nil,
          primary_media_type: primary_rel&.end_with?(".mp4") ? "video" : "other",
          background_music: build_music_asset(project_id, dir, state),
          montage: montage_state,
          montage_status: montage_state.is_a?(Hash) ? montage_state["status"] : nil,
          final_video_url: final_video_url(project_id, dir, primary_rel),
          characters: Array(state["characters"]).map(&:to_s),
          models: effective_models(state),
          models_catalog_stale: Arneis::ModelCatalog.stale?,
          assets: assets
        }
      end

      # Persists the per-project model selection under state["models"] (string keys), e.g. {"video" => "veo-3.1-generate-001"}.
      def set_project_models(project_id, patch)
        dir = safe_project_dir(project_id)
        state_file = dir && File.join(dir, ".state.yaml")
        return {success: false, status: "not_found", error: "Project not found"} unless state_file && File.exist?(state_file)
        return {success: false, status: "invalid", error: "Body must be a JSON object like {\"video\": \"<model_id>\"}"} unless patch.is_a?(Hash) && !patch.empty?

        patch.each do |kind, id|
          kind = kind.to_s
          unless Arneis::ModelCatalog::KINDS.include?(kind)
            return {success: false, status: "invalid", error: "Unknown model kind '#{kind}' (allowed: #{Arneis::ModelCatalog::KINDS.join(", ")})"}
          end
          unless Arneis::ModelCatalog.find(kind, id.to_s)
            return {success: false, status: "invalid", error: "Unknown #{kind} model '#{id}' (not in etc/models.yaml)"}
          end
          unless Arneis::ModelCatalog.supported?(kind, id.to_s)
            return {success: false, status: "invalid", error: "#{kind} model '#{id}' is not wired yet (supported: false in etc/models.yaml)"}
          end
        end

        @mutex.synchronize do
          state = YAML.load_file(state_file) || {}
          models = state["models"].is_a?(Hash) ? state["models"] : {}
          patch.each { |kind, id| models[kind.to_s] = id.to_s }
          state["models"] = models
          File.write(state_file, state.to_yaml)
          {success: true, models: effective_models(state)}
        end
      end

      def effective_models(state)
        overrides = (state.is_a?(Hash) && state["models"].is_a?(Hash)) ? state["models"] : {}
        Arneis::ModelCatalog::KINDS.to_h { |k| [k, overrides[k] || Arneis::ModelCatalog.default_id(k)] }
      end

      # Persists the project cast under state["characters"] (validated against data/characters ids).
      def set_project_characters(project_id, ids, known_ids)
        dir = safe_project_dir(project_id)
        state_file = dir && File.join(dir, ".state.yaml")
        return {success: false, status: "not_found", error: "Project not found"} unless state_file && File.exist?(state_file)
        unless ids.is_a?(Array) && ids.all? { |i| i.is_a?(String) }
          return {success: false, status: "invalid", error: "characters must be an array of character ids"}
        end

        unknown = ids - known_ids
        return {success: false, status: "invalid", error: "Unknown character(s): #{unknown.join(", ")}"} unless unknown.empty?

        @mutex.synchronize do
          state = YAML.load_file(state_file) || {}
          state["characters"] = ids.uniq
          File.write(state_file, state.to_yaml)
          {success: true, characters: state["characters"]}
        end
      end

      # Timeline trim: sets in_sec / out_sec (nil = clip end) on one item and marks the montage pending.
      def trim_asset(project_id, asset_id, body)
        dir = safe_project_dir(project_id)
        return {success: false, status: "not_found", error: "Project not found"} unless dir
        return {success: false, status: "invalid", error: "Body must be a JSON object"} unless body.is_a?(Hash)

        %w[in_sec out_sec].each do |k|
          next unless body.key?(k)
          next if k == "out_sec" && body[k].nil?
          return {success: false, status: "invalid", error: "#{k} must be a number"} unless body[k].is_a?(Numeric) && body[k].to_f.finite?
        end

        @mutex.synchronize do
          state_file = File.join(dir, ".state.yaml")
          state = YAML.load_file(state_file)
          target = asset_id.to_s.start_with?("scene_", "page_", "slide_") ? find_state_item(state, asset_id.to_s) : nil
          return {success: false, status: "not_found", error: "Asset not found: #{asset_id}"} unless target.is_a?(Hash)

          in_sec = (body.key?("in_sec") ? body["in_sec"] : target["in_sec"] || 0).to_f.round(2)
          out_raw = body.key?("out_sec") ? body["out_sec"] : target["out_sec"]
          out_sec = out_raw&.to_f&.round(2)
          return {success: false, status: "invalid", error: "in_sec must be >= 0"} if in_sec.negative?

          rel = artifact_rel_path(asset_id.to_s)
          full = rel && media_duration(File.join(dir, rel))
          out_sec = nil if out_sec && full && out_sec >= full # clamp: past the clip end means "to the end"
          if out_sec && out_sec <= in_sec
            return {success: false, status: "invalid", error: "out_sec (#{out_sec}) must be greater than in_sec (#{in_sec})"}
          end
          if full && in_sec >= full
            return {success: false, status: "invalid", error: "in_sec (#{in_sec}) must be before the clip end (#{full.round(2)}s)"}
          end

          target["in_sec"] = in_sec
          if out_sec.nil?
            target.delete("out_sec")
          else
            target["out_sec"] = out_sec
          end
          state["montage"] = {} unless state["montage"].is_a?(Hash)
          state["montage"]["status"] = "pending"
          File.write(state_file, state.to_yaml)
          {success: true, asset_id: asset_id, in_sec: in_sec, out_sec: out_sec, montage_status: "pending"}
        end
      end

      # Media duration via ffprobe, cached by path + mtime + size (never recomputed on every SSE poll).
      def media_duration(abs_path)
        return nil unless File.file?(abs_path)

        st = File.stat(abs_path)
        key = [st.mtime.to_f, st.size]
        cached = @duration_mutex.synchronize { @duration_cache[abs_path] }
        return cached[2] if cached && cached[0, 2] == key

        dur = probe_duration(abs_path)
        @duration_mutex.synchronize { @duration_cache[abs_path] = [*key, dur] }
        dur
      end

      def update_asset_state(project_id, asset_id, patch)
        dir = safe_project_dir(project_id)
        return {success: false, error: "Project not found"} unless dir

        @mutex.synchronize do
          state_file = File.join(dir, ".state.yaml")
          state = YAML.load_file(state_file)
          target = find_state_item(state, asset_id)
          return {success: false, error: "Asset not found: #{asset_id}"} unless target

          target["approved"] = !!patch["approved"] if patch.key?("approved")
          target["locked"] = !!patch["locked"] if patch.key?("locked")
          if patch.key?("poster_time_sec")
            val = patch["poster_time_sec"]
            target["poster_time_sec"] = val&.to_f&.round(2)
          end

          File.write(state_file, state.to_yaml)
          {success: true, asset_id: asset_id, state: target}
        end
      end

      def reorder_assets(project_id, ordered_ids)
        dir = safe_project_dir(project_id)
        return {success: false, error: "Project not found"} unless dir
        return {success: false, error: "ordered_ids must be a non-empty array"} unless ordered_ids.is_a?(Array) && !ordered_ids.empty?

        @mutex.synchronize do
          state_file = File.join(dir, ".state.yaml")
          state = YAML.load_file(state_file)
          key = if state["scenes"]
            "scenes"
          elsif state["pages"]
            "pages"
          end
          return {success: false, error: "Project does not support reordering"} unless key

          prefix = (key == "scenes") ? "scene_" : "page_"
          id_field = (key == "scenes") ? "scene" : "page"

          items_by_id = state[key].each_with_object({}) { |item, h| h["#{prefix}#{item[id_field]}"] = item }
          new_list = ordered_ids.filter_map { |aid| items_by_id.delete(aid.to_s) }
          # Append any remaining items that weren't in ordered_ids to prevent accidental data loss
          new_list.concat(items_by_id.values)

          state[key] = new_list
          state["montage"]["status"] = "pending" if state["montage"].is_a?(Hash)
          state["final_story_assembly"]["status"] = "pending" if state["final_story_assembly"].is_a?(Hash)

          File.write(state_file, state.to_yaml)
          {success: true, order: new_list.map { |i| "#{prefix}#{i[id_field]}" }}
        end
      end

      def restore_take(project_id, asset_id, take_id)
        dir = safe_project_dir(project_id)
        return {success: false, error: "Project not found"} unless dir
        return {success: false, error: "Invalid take_id"} if take_id.to_s.include?("..") || take_id.to_s.include?("/")

        @mutex.synchronize do
          state_file = File.join(dir, ".state.yaml")
          state = YAML.load_file(state_file)
          target = find_state_item(state, asset_id)
          return {success: false, error: "Asset not found: #{asset_id}"} unless target
          return {success: false, error: "Asset is locked"} if target["locked"]

          trash_take_dir = File.join(dir, ".trash", take_id)
          return {success: false, error: "Take not found"} unless Dir.exist?(trash_take_dir)

          dest_rel = artifact_rel_path(asset_id)
          return {success: false, error: "Unsupported asset_id"} unless dest_rel

          dest_path = File.join(dir, dest_rel)
          src_file = File.join(trash_take_dir, File.basename(dest_path))
          return {success: false, error: "Media file missing in take"} unless File.exist?(src_file)

          # Archive current version before restoring
          if File.exist?(dest_path)
            backup_dir = File.join(dir, ".trash", "#{Time.now.strftime("%Y%m%d_%H%M%S")}_#{asset_id}_pre_restore")
            FileUtils.mkdir_p(backup_dir)
            FileUtils.mv(dest_path, File.join(backup_dir, File.basename(dest_path)))
            FileUtils.mv("#{dest_path}.asset.json", File.join(backup_dir, "#{File.basename(dest_path)}.asset.json")) if File.exist?("#{dest_path}.asset.json")
          end

          FileUtils.mkdir_p(File.dirname(dest_path))
          FileUtils.cp(src_file, dest_path)
          src_json = "#{src_file}.asset.json"
          FileUtils.cp(src_json, "#{dest_path}.asset.json") if File.exist?(src_json)

          target["status"] = "done"
          state["montage"]["status"] = "pending" if state["montage"].is_a?(Hash)
          state["final_story_assembly"]["status"] = "pending" if state["final_story_assembly"].is_a?(Hash)
          File.write(state_file, state.to_yaml)

          {success: true, restored: take_id, asset_id: asset_id}
        end
      end

      # "Rigenera": archive the current take of one asset into .trash/ and reset it
      # to pending WITHOUT new feedback (existing feedback/feedback_history are kept).
      # Uses the same .trash/<ts>_<asset_id>/ layout as Arneis::Cli#feedback.
      def regenerate_asset(project_id, asset_id)
        dir = safe_project_dir(project_id)
        return {success: false, status: "not_found", error: "Project not found"} unless dir

        asset_id = asset_id.to_s
        @mutex.synchronize do
          state_file = File.join(dir, ".state.yaml")
          state = YAML.load_file(state_file)
          target = find_state_item(state, asset_id)
          return {success: false, status: "not_found", error: "Asset not found: #{asset_id}"} unless target.is_a?(Hash)
          if target["locked"]
            return {success: false, status: "locked", error: "Asset #{asset_id} is locked. Unlock it first."}
          end

          trash_dir = File.join(dir, ".trash", "#{Time.now.strftime("%Y%m%d_%H%M%S")}_#{asset_id}")
          trashed = regenerate_trash_candidates(dir, asset_id).select { |f| File.exist?(f) }
          unless trashed.empty?
            FileUtils.mkdir_p(trash_dir)
            trashed.each { |f| FileUtils.mv(f, File.join(trash_dir, File.basename(f))) }
          end

          target["status"] = "pending"
          %w[error operation_id started_at finished_at].each { |k| target.delete(k) }

          %w[montage post_production_gif final_story_assembly].each do |k|
            state[k]["status"] = "pending" if state[k].is_a?(Hash)
          end
          state.each do |k, v|
            v["status"] = "pending" if k.start_with?("final_audio_") && v.is_a?(Hash)
          end
          state["status"] = "in_progress"

          File.write(state_file, state.to_yaml)
          {
            success: true,
            asset_id: asset_id,
            trashed: trashed.map { |f| File.basename(f) },
            trash_dir: trashed.empty? ? nil : File.basename(trash_dir)
          }
        end
      end

      def record_feedback(project_id, prompt:, target_id: nil, force: false)
        dir = safe_project_dir(project_id)
        return {success: false, error: "Project not found"} unless dir
        return {success: false, error: "Prompt cannot be empty"} if prompt.to_s.strip.empty?

        state_file = File.join(dir, ".state.yaml")
        state = YAML.load_file(state_file)
        items = state["scenes"] || state["pages"] || []

        resolved_target = target_id.to_s.strip
        if resolved_target.empty?
          resolved_target = resolve_target_via_gemini(state, items, prompt)
          if resolved_target == "unknown" || resolved_target.empty?
            candidates = items.map do |i|
              aid = state["scenes"] ? "scene_#{i["scene"]}" : "page_#{i["page"]}"
              {id: aid, description: i["description"]}
            end
            candidates << {id: "background_music", description: "Background music"} if state["background_music"]
            return {success: false, status: "needs_confirmation", message: "Could not unambiguously identify target asset", candidates: candidates}
          end
        end

        target_obj = find_state_item(state, resolved_target)
        return {success: false, error: "Target asset not found: #{resolved_target}"} unless target_obj
        if target_obj["locked"] && !force
          return {success: false, status: "locked", error: "Asset #{resolved_target} is locked. Unlock it first or pass force=true."}
        end

        # Delegate to Arneis::Cli#feedback so CLI and Web share 100% identical trash & state logic
        cli = Arneis::Cli.new
        cli.options = {prompt: prompt, target: resolved_target, force: force}
        cli.feedback(dir)

        {success: true, target_id: resolved_target, prompt: prompt}
      end

      private

      def summarize_project(id, dir, state_file)
        state = YAML.load_file(state_file)
        kind = detect_kind(dir, state)
        items = state["scenes"] || state["pages"] || state["slides"] || []
        done_count = items.count { |i| %w[done verified].include?(i["status"]) }
        pending_count = items.count { |i| %w[pending in_progress polling].include?(i["status"]) }
        failed_count = items.count { |i| i["status"] == "failed" }
        total_cost = Dir.glob(File.join(dir, "**", "*.asset.json")).sum do |jf|
          JSON.parse(File.read(jf))["cost_usd"].to_f
        rescue
          0.0
        end.round(2)

        montage_state = state["montage"] || state["final_story_assembly"]
        {
          id: id,
          title: state["project_title"] || state["story_title"] || state["presentation_title"] || id,
          kind: kind,
          status: state["status"] || "unknown",
          updated_at: File.mtime(state_file).iso8601,
          asset_count: items.size,
          done_count: done_count,
          pending_count: pending_count,
          failed_count: failed_count,
          total_cost_usd: total_cost,
          needs_remux: montage_state.is_a?(Hash) && montage_state["status"] == "pending"
        }
      rescue => e
        {id: id, title: id, kind: "Unknown", status: "error", error: e.message, updated_at: File.mtime(state_file).iso8601, asset_count: 0, done_count: 0, pending_count: 0, failed_count: 0, total_cost_usd: 0.0}
      end

      def detect_kind(dir, state)
        yamls = Dir.glob(File.join(dir, "*.yaml")).reject { |f| File.basename(f) == ".state.yaml" }
        unless yamls.empty?
          spec = YAML.load_file(yamls.first)
          return spec["kind"] if spec.is_a?(Hash) && spec["kind"]
        end
        return "VideoProject" if state["scenes"]
        return "KidsStory" if state["pages"]
        return "PowerColon" if state["slides"]
        return "CharacterImage" if state["image"]

        "Unknown"
      rescue
        "Unknown"
      end

      def probe_duration(abs_path)
        out, _err, status = Open3.capture3("ffprobe", "-v", "error", "-show_entries", "format=duration",
          "-of", "default=noprint_wrappers=1:nokey=1", abs_path)
        return nil unless status.success?

        val = Float(out.strip, exception: false)
        val&.positive? ? val.round(3) : nil
      rescue SystemCallError
        nil
      end

      # Final montage = spec output_filename (default final_video.mp4), else the detected primary mp4.
      def final_video_url(project_id, dir, primary_rel)
        name = spec_output_filename(dir) || "final_video.mp4"
        rel = File.file?(File.join(dir, name)) ? name : nil
        rel ||= primary_rel if primary_rel&.end_with?(".mp4")
        return nil unless rel

        "/media/#{project_id}/#{rel}?v=#{File.mtime(File.join(dir, rel)).to_i}"
      end

      def spec_output_filename(dir)
        yaml = Dir.glob(File.join(dir, "*.yaml")).first
        return nil unless yaml

        spec = YAML.load_file(yaml)
        return nil unless spec.is_a?(Hash)

        name = (spec["spec"].is_a?(Hash) && spec["spec"]["output_filename"]) || spec["output_filename"]
        name ? File.basename(name.to_s) : nil
      rescue
        nil
      end

      def keyframe_url(project_id, dir, rel)
        return nil if rel.nil? || rel.to_s.empty? || rel.to_s.include?("..")

        abs = File.expand_path(File.join(dir, rel.to_s))
        return nil unless abs.start_with?("#{dir}/") && File.file?(abs)

        "/media/#{project_id}/#{rel}?v=#{File.mtime(abs).to_i}"
      end

      def detect_primary_media(dir, state, kind)
        case kind
        when "VideoProject"
          mp4 = Dir.glob(File.join(dir, "*.mp4")).first
          mp4 ? File.basename(mp4) : nil
        when "CharacterImage"
          File.exist?(File.join(dir, "character_image.png")) ? "character_image.png" : nil
        when "PowerColon"
          File.exist?(File.join(dir, "presentation.html")) ? "presentation.html" : nil
        end
      end

      def build_assets(project_id, dir, state, kind)
        if state["scenes"]
          state["scenes"].each_with_index.map do |scene, idx|
            num = scene["scene"]
            aid = "scene_#{num}"
            rel = "video/scene_#{num}/video.mp4"
            build_asset_entry(project_id, dir, aid, idx + 1, "video", asset_title(scene, "Scene #{num}"), scene, rel)
          end
        elsif state["pages"]
          state["pages"].each_with_index.map do |page, idx|
            num = page["page"]
            aid = "page_#{num}"
            rel = "pages/page_#{num}/illustration.png"
            build_asset_entry(project_id, dir, aid, idx + 1, "image", asset_title(page, "Page #{num}"), page, rel)
          end
        elsif state["slides"]
          state["slides"].each_with_index.map do |slide, idx|
            aid = "slide_#{idx}"
            fname = slide.dig("image", "filename") || "slide_#{format("%02d", idx + 1)}_illustration.png"
            rel = "assets/#{fname}"
            build_asset_entry(project_id, dir, aid, idx + 1, "image", asset_title(slide, "Slide #{idx + 1}"), slide, rel)
          end
        elsif state["image"]
          [build_asset_entry(project_id, dir, "image", 1, "image", "Character Portrait", state["image"], "character_image.png")]
        else
          []
        end
      end

      TITLE_MAX_CHARS = 48
      TITLE_MAX_WORDS = 7
      TITLE_BOILERPLATE = [
        /\A(a|an|the)\s+/i,
        /\A\d+(\.\d+)?[- ]?(second|sec|s)\b[- ]*/i,
        /\A(cheesy|cinematic|epic|retro|vintage)\s+/i,
        /\A\d0s\s+/i,
        /\A(shot|scene|clip|video|image|illustration|picture|photo)\s+(of|showing|with)\s+/i
      ].freeze

      # Human card title: explicit `title` key, else a short title derived from the description, else the fallback.
      def asset_title(item, fallback)
        explicit = item["title"].to_s.strip
        return explicit unless explicit.empty?

        derived = derive_title(item["description"] || item["prompt"])
        derived.empty? ? fallback : derived
      end

      def derive_title(text)
        s = text.to_s.gsub(/\s+/, " ").strip
        return "" if s.empty?

        s = s.split(/(?<=[.!?;:])\s/).first.to_s
        loop do
          before = s
          TITLE_BOILERPLATE.each { |re| s = s.sub(re, "") }
          break if s == before
        end
        words = s.split
        truncated = words.size > TITLE_MAX_WORDS
        s = words.first(TITLE_MAX_WORDS).join(" ").sub(/[\s.,;:!?\-–—]+\z/, "")
        if s.length > TITLE_MAX_CHARS
          s = s[0, TITLE_MAX_CHARS - 1].sub(/\s+\S*\z/, "")
          truncated = true
        end
        return "" if s.empty?

        s = s[0].upcase + s[1..]
        truncated ? "#{s}…" : s
      end

      def build_music_asset(project_id, dir, state)
        return nil unless state["background_music"].is_a?(Hash)

        build_asset_entry(project_id, dir, "background_music", 0, "audio", "Background Music", state["background_music"], "audio/background_music.wav")
      end

      def build_asset_entry(project_id, dir, asset_id, order_pos, media_type, label, item, rel_path)
        abs_path = File.join(dir, rel_path)
        has_media = File.exist?(abs_path)
        is_mock = File.exist?("#{abs_path}.mock")
        receipt = read_receipt("#{abs_path}.asset.json")
        prompt_file = File.join(File.dirname(abs_path), "prompt.txt")
        enhanced_prompt = File.exist?(prompt_file) ? File.read(prompt_file).strip : nil

        eval_score = extract_eval_score(receipt)
        takes = list_trash_takes(project_id, dir, asset_id, File.basename(rel_path))
        model = item["model"] || receipt["model"] || default_model_for(media_type)
        eta = model_eta_stats(model)

        {
          id: asset_id,
          position: order_pos,
          media_type: media_type,
          label: label,
          description: item["description"] || item["prompt"] || "",
          text: item["text"],
          enhanced_prompt: enhanced_prompt,
          status: item["status"] || "pending",
          error: item["error"],
          error_hint: item["error_hint"],
          operation_id: item["operation_id"],
          has_media: has_media,
          is_mock: is_mock,
          media_url: has_media ? "/media/#{project_id}/#{rel_path}?v=#{File.mtime(abs_path).to_i}" : nil,
          approved: !!item["approved"],
          locked: !!item["locked"],
          poster_time_sec: item["poster_time_sec"],
          feedback: item["feedback"],
          feedback_history: item["feedback_history"] || [],
          eval_score: eval_score,
          cost_usd: receipt["cost_usd"].to_f,
          duration_sec: receipt["duration_sec"],
          model: model,
          started_at: item["started_at"],
          finished_at: item["finished_at"],
          eta_sec: eta[:eta_sec],
          eta_samples: eta[:samples],
          trash_takes: takes,
          in_sec: item["in_sec"]&.to_f || 0.0,
          out_sec: item["out_sec"]&.to_f,
          keyframe_url: keyframe_url(project_id, dir, item["keyframe"]),
          characters: Array(item["characters"]).map(&:to_s),
          keyframe_model: item["keyframe_model"],
          media_duration_sec: (has_media && media_type != "image") ? media_duration(abs_path) : nil
        }
      end

      DEFAULT_ETA_SEC = 60

      def default_model_for(media_type)
        case media_type
        when "video" then Arneis::Models::VEO_DEFAULT
        when "image" then Arneis::Models::IMAGEN_DEFAULT
        when "audio" then Arneis::Models::LYRIA_CLIP
        end
      rescue NameError
        nil
      end

      # Self-calibrating ETA: median of past successful generation durations per model
      # (from .state.yaml started_at/finished_at and *.asset.json duration_sec), default 60s.
      def model_eta_stats(model)
        @eta_cache ||= build_eta_cache
        @eta_cache_at ||= Time.now
        samples = @eta_cache[model] || []
        return {eta_sec: DEFAULT_ETA_SEC, samples: 0} if samples.empty?

        sorted = samples.sort
        {eta_sec: sorted[sorted.size / 2].round, samples: samples.size}
      end

      def build_eta_cache
        cache = Hash.new { |h, k| h[k] = [] }
        Dir.glob(File.join(@out_dir, "*", ".state.yaml")).each do |sf|
          st = YAML.load_file(sf)
          (Array(st["scenes"]) + Array(st["pages"])).each do |entry|
            next unless entry.is_a?(Hash) && %w[done verified done_with_warnings].include?(entry["status"])
            next unless entry["model"] && entry["started_at"] && entry["finished_at"]

            dur = Time.parse(entry["finished_at"].to_s) - Time.parse(entry["started_at"].to_s)
            cache[entry["model"]] << dur if dur.positive? && dur < 3600
          end
        rescue
          next
        end
        Dir.glob(File.join(@out_dir, "*", "**", "*.asset.json")).each do |jf|
          r = JSON.parse(File.read(jf))
          next unless r["status"] == "done" && r["model"] && r["duration_sec"].to_f.positive?

          cache[r["model"]] << r["duration_sec"].to_f
        rescue
          next
        end
        cache
      end

      ETA_CACHE_TTL_SEC = 60

      # The ETA stats glob every project in out/: recompute at most once a minute, not on every SSE poll.
      def expire_eta_cache_if_old
        return unless @eta_cache_at && Time.now - @eta_cache_at > ETA_CACHE_TTL_SEC

        @eta_cache = nil
        @eta_cache_at = nil
      end

      def read_receipt(json_path)
        return {} unless File.exist?(json_path)

        JSON.parse(File.read(json_path))
      rescue
        {}
      end

      def extract_eval_score(receipt)
        return receipt.dig("eval", "score") if receipt.dig("eval", "score")

        eval_keys = receipt.keys.select { |k| k.start_with?("eval_") }
        eval_keys.map { |k| receipt.dig(k, "score") }.compact.min
      end

      def list_trash_takes(project_id, dir, asset_id, filename)
        trash_root = File.join(dir, ".trash")
        return [] unless Dir.exist?(trash_root)

        Dir.children(trash_root).sort.reverse.filter_map do |ts_dir|
          next unless ts_dir.end_with?("_#{asset_id}") || ts_dir.include?("_#{asset_id}_")

          candidate = File.join(trash_root, ts_dir, filename)
          next unless File.exist?(candidate)

          {
            id: ts_dir,
            timestamp: File.mtime(candidate).iso8601,
            filename: filename,
            url: "/media/#{project_id}/.trash/#{ts_dir}/#{filename}"
          }
        end
      end

      def find_state_item(state, asset_id)
        return state["background_music"] if asset_id == "background_music"
        return state["image"] if asset_id == "image"

        if asset_id.start_with?("scene_") && state["scenes"].is_a?(Array)
          num = asset_id.split("_").last.to_i
          return state["scenes"].find { |s| s["scene"] == num }
        end

        if asset_id.start_with?("page_") && state["pages"].is_a?(Array)
          num = asset_id.split("_").last.to_i
          return state["pages"].find { |p| p["page"] == num }
        end

        if asset_id.start_with?("slide_") && state["slides"].is_a?(Array)
          idx = asset_id.split("_").last.to_i
          return state["slides"][idx]
        end

        nil
      end

      def artifact_rel_path(asset_id)
        return "audio/background_music.wav" if asset_id == "background_music"
        return "character_image.png" if asset_id == "image"

        if asset_id.start_with?("scene_")
          num = asset_id.split("_").last
          return "video/scene_#{num}/video.mp4"
        end
        if asset_id.start_with?("page_")
          num = asset_id.split("_").last
          return "pages/page_#{num}/illustration.png"
        end
        nil
      end

      # Same file set Arneis::Cli#feedback moves into .trash/ for each asset type.
      def regenerate_trash_candidates(dir, asset_id)
        media_rel = artifact_rel_path(asset_id)
        return [] unless media_rel

        media = File.join(dir, media_rel)
        files = [media, "#{media}.asset.json", "#{media}.mock"]
        if asset_id.start_with?("scene_")
          files << File.join(File.dirname(media), "prompt.txt")
        elsif asset_id.start_with?("page_")
          files << File.join(File.dirname(media), "story_text.txt")
          files << File.join(File.dirname(media), "prompt.txt")
        end
        files
      end

      def resolve_target_via_gemini(state, items, prompt)
        asset_list = items.map { |i| "ID: #{state["scenes"] ? "scene_#{i["scene"]}" : "page_#{i["page"]}"}, Description: #{i["description"]}" }
        asset_list << "ID: background_music, Description: Background music for the project" if state["background_music"]

        gemini = Generator::Gemini.new
        id_prompt = <<~PROMPT
          Based on the user director feedback: "#{prompt}"
          Identify which single Asset ID they are referring to from this list:
          #{asset_list.join("\n")}

          Output ONLY the Asset ID (e.g. 'scene_2' or 'background_music'). If unclear or ambiguous, output 'unknown'.
        PROMPT
        resp = gemini.generate(id_prompt)
        resp[:content].to_s.strip.gsub(/['"`]/, "")
      rescue
        "unknown"
      end
    end
  end
end
