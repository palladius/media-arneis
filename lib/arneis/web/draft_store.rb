# frozen_string_literal: true

require "yaml"
require "fileutils"
require "securerandom"
require "time"
require_relative "../model_catalog"

module Arneis
  module Web
    # Filesystem-backed New-Project-Wizard drafts: out/.drafts/<id>.yaml (gitignored with out/).
    # Drafts only ever hold character ids (never paths/photos), so private characters stay on disk where they are.
    class DraftStore
      ID_RE = /\A[a-z0-9_-]{6,64}\z/
      CHARACTER_ID_RE = /\A[a-z0-9][a-z0-9_-]{0,63}\z/
      LANGUAGES = %w[it en].freeze
      CRITICS = %w[plot likeness graphics].freeze
      ASPECT_RATIOS = %w[16:9 9:16 1:1].freeze
      TARGET_KINDS = %w[VideoProject].freeze
      SCENES_RANGE = (2..8)
      STEP_RANGE = (1..5)
      ROUNDS_RANGE = (1..50)
      THRESHOLD_RANGE = (0..10)
      IMMUTABLE_KEYS = %w[id created_at updated_at status].freeze
      # Free-form wizard fields filled by later steps (pitch cards, storyboard, title/end card, music, ...).
      FREEFORM_KEYS = {
        "title" => String, "theme" => String, "trailer_title" => String, "trailer_subtitle" => String,
        "end_text" => String, "ideas" => Array, "picked_idea" => [Hash, Integer, NilClass],
        "storyboard" => [Array, Hash], "scene_cast" => [Array, Hash], "style" => Hash,
        "background_music" => [Hash, String], "notes" => String
      }.freeze
      VALIDATED_KEYS = %w[kind step scenes languages tone cast models budget critics aspect_ratio].freeze
      KNOWN_KEYS = (FREEFORM_KEYS.keys + VALIDATED_KEYS).freeze

      attr_reader :out_dir, :drafts_dir

      def initialize(out_dir)
        @out_dir = File.expand_path(out_dir)
        @drafts_dir = File.join(@out_dir, ".drafts")
        @mutex = Mutex.new
      end

      def self.defaults
        {
          "kind" => "VideoProject",
          "status" => "draft",
          "step" => 1,
          "title" => "",
          "theme" => "",
          "scenes" => 4,
          "languages" => ["it"],
          "tone" => [],
          "cast" => [],
          "models" => ModelCatalog::KINDS.to_h { |k| [k, ModelCatalog.default_id(k)] }.compact,
          "budget" => {"max_rounds_per_scene" => 10},
          "critics" => {
            "plot" => {"enabled" => true, "threshold" => 9},
            "likeness" => {"enabled" => true, "threshold" => 8.5},
            "graphics" => {"enabled" => false, "threshold" => 8}
          }
        }
      end

      # Returns the safe absolute path for a draft id, or nil for malformed / traversal ids.
      def draft_path(id)
        return nil unless id.is_a?(String) && ID_RE.match?(id)

        path = File.expand_path(File.join(@drafts_dir, "#{id}.yaml"))
        path.start_with?("#{@drafts_dir}/") ? path : nil
      end

      # Accepts create({"theme" => ...}) as well as create("theme" => ...) / create(theme: ...) (Ruby 3 kwargs).
      # Per-draft asset folder (pitch images): out/.drafts/<id>/, or nil for malformed ids.
      def asset_dir(id)
        path = draft_path(id)
        path&.delete_suffix(".yaml")
      end

      def create(attrs = {}, known_cast: nil, **more)
        attrs = stringify(attrs || {}).merge(stringify(more))
        err = validate(attrs, known_cast: known_cast)
        raise ArgumentError, err if err

        now = Time.now.utc.iso8601
        draft = deep_merge(self.class.defaults, stringify(attrs))
        @mutex.synchronize do
          id = generate_id
          draft = {"id" => id}.merge(draft).merge("created_at" => now, "updated_at" => now)
          write(draft_path(id), draft)
        end
        draft
      end

      def get(id)
        path = draft_path(id)
        return nil unless path && File.file?(path)

        YAML.safe_load_file(path)
      rescue Psych::Exception
        nil
      end

      def update(id, patch, known_cast: nil)
        path = draft_path(id)
        return {success: false, status: "not_found", error: "Draft not found"} unless path && File.file?(path)
        return {success: false, status: "invalid", error: "Body must be a JSON object"} unless patch.is_a?(Hash)

        patch = stringify(patch)
        err = validate(patch, known_cast: known_cast)
        return {success: false, status: "invalid", error: err} if err

        @mutex.synchronize do
          draft = YAML.safe_load_file(path) || {}
          draft = deep_merge(draft, patch)
          draft["updated_at"] = Time.now.utc.iso8601
          write(path, draft)
          {success: true, draft: draft}
        end
      end

      # Internal transition draft -> created (status is immutable through #update).
      def mark_created(id, project_id)
        path = draft_path(id)
        return nil unless path && File.file?(path)

        @mutex.synchronize do
          draft = YAML.safe_load_file(path) || {}
          draft.merge!("status" => "created", "project_id" => project_id, "updated_at" => Time.now.utc.iso8601)
          write(path, draft)
          draft
        end
      end

      # Synoptic-friendly summaries (kind: "Draft"), newest first.
      def list
        return [] unless Dir.exist?(@drafts_dir)

        Dir.glob(File.join(@drafts_dir, "*.yaml")).filter_map do |path|
          id = File.basename(path, ".yaml")
          next unless ID_RE.match?(id)

          d = YAML.safe_load_file(path) || {}
          next if d["status"] == "created" # it is a real project now

          summarize(id, d, path)
        rescue Psych::Exception
          nil
        end.sort_by { |s| s[:updated_at].to_s }.reverse
      end

      # Returns an error message for an invalid patch/attrs hash, or nil when valid.
      def validate(patch, known_cast: nil)
        return "Body must be a JSON object" unless patch.is_a?(Hash)

        stringify(patch).each do |key, value|
          return "'#{key}' cannot be changed" if IMMUTABLE_KEYS.include?(key)
          return "Unknown draft key '#{key}' (allowed: #{KNOWN_KEYS.join(", ")})" unless KNOWN_KEYS.include?(key)

          err = if FREEFORM_KEYS.key?(key)
            validate_type(key, value, Array(FREEFORM_KEYS[key]))
          else
            send(:"validate_#{key}", value, known_cast)
          end
          return err if err
        end
        nil
      end

      private

      def summarize(id, d, path)
        title = [d["title"], d["theme"]].map { |t| t.to_s.strip }.find { |t| !t.empty? } || "Untitled draft"
        {
          id: id,
          title: title[0, 80],
          kind: "Draft",
          target_kind: d["kind"] || "VideoProject",
          status: "draft",
          step: d["step"] || 1,
          scenes: d["scenes"],
          cast: Array(d["cast"]),
          updated_at: d["updated_at"] || File.mtime(path).utc.iso8601,
          asset_count: 0,
          done_count: 0,
          pending_count: 0,
          failed_count: 0,
          total_cost_usd: 0.0,
          needs_remux: false
        }
      end

      def validate_type(key, value, types)
        (types.any? { |t| value.is_a?(t) }) ? nil : "'#{key}' must be #{types.map(&:name).join(" or ")}"
      end

      def validate_kind(value, _known)
        TARGET_KINDS.include?(value) ? nil : "kind must be one of #{TARGET_KINDS.join(", ")}"
      end

      def validate_step(value, _known)
        int_in?(value, STEP_RANGE) ? nil : "step must be an integer in #{STEP_RANGE}"
      end

      def validate_scenes(value, _known)
        int_in?(value, SCENES_RANGE) ? nil : "scenes must be an integer in #{SCENES_RANGE}"
      end

      def validate_languages(value, _known)
        ok = value.is_a?(Array) && !value.empty? && value.all? { |l| LANGUAGES.include?(l) }
        ok ? nil : "languages must be a non-empty subset of #{LANGUAGES.join(", ")}"
      end

      def validate_tone(value, _known)
        ok = value.is_a?(Array) && value.size <= 10 && value.all? { |t| t.is_a?(String) && t.size <= 60 }
        ok ? nil : "tone must be a list of up to 10 short strings"
      end

      def validate_cast(value, known)
        return "cast must be a list of character ids" unless value.is_a?(Array) && value.all? { |c| c.is_a?(String) && CHARACTER_ID_RE.match?(c) }

        unknown = known ? value - known : []
        unknown.empty? ? nil : "Unknown character id(s): #{unknown.join(", ")}"
      end

      def validate_models(value, _known)
        return "models must be an object like {\"video\": \"<model_id>\"}" unless value.is_a?(Hash)

        value.each do |kind, id|
          return "Unknown model kind '#{kind}'" unless ModelCatalog::KINDS.include?(kind.to_s)
          return "Unknown #{kind} model '#{id}' (not in etc/models.yaml)" unless ModelCatalog.find(kind.to_s, id.to_s)
          return "#{kind} model '#{id}' is not wired yet" unless ModelCatalog.supported?(kind.to_s, id.to_s)
        end
        nil
      end

      def validate_budget(value, _known)
        return "budget must be an object" unless value.is_a?(Hash)

        value.each do |k, v|
          case k.to_s
          when "max_rounds_per_scene"
            return "budget.max_rounds_per_scene must be an integer in #{ROUNDS_RANGE}" unless int_in?(v, ROUNDS_RANGE)
          when "max_total_usd"
            valid_usd = v.nil? || (v.is_a?(Numeric) && v >= 0)
            return "budget.max_total_usd must be a non-negative number" unless valid_usd
          else
            return "Unknown budget key '#{k}'"
          end
        end
        nil
      end

      def validate_critics(value, _known)
        return "critics must be an object" unless value.is_a?(Hash)

        value.each do |name, cfg|
          return "Unknown critic '#{name}' (allowed: #{CRITICS.join(", ")})" unless CRITICS.include?(name.to_s)
          return "critics.#{name} must be an object" unless cfg.is_a?(Hash)

          cfg.each do |k, v|
            case k.to_s
            when "enabled"
              return "critics.#{name}.enabled must be true/false" unless [true, false].include?(v)
            when "threshold"
              return "critics.#{name}.threshold must be a number in #{THRESHOLD_RANGE}" unless v.is_a?(Numeric) && THRESHOLD_RANGE.cover?(v)
            when "persona"
              return "critics.#{name}.persona must be a string" unless v.is_a?(String) && v.size <= 4000
            else
              return "Unknown critics.#{name} key '#{k}'"
            end
          end
        end
        nil
      end

      def validate_aspect_ratio(value, _known)
        ASPECT_RATIOS.include?(value) ? nil : "aspect_ratio must be one of #{ASPECT_RATIOS.join(", ")}"
      end

      def int_in?(value, range)
        value.is_a?(Integer) && range.cover?(value)
      end

      def generate_id
        loop do
          id = "#{Time.now.strftime("%Y%m%d")}-#{SecureRandom.hex(3)}"
          return id unless File.exist?(draft_path(id))
        end
      end

      def write(path, data)
        FileUtils.mkdir_p(File.dirname(path))
        tmp = "#{path}.tmp-#{Process.pid}-#{Thread.current.object_id}"
        File.write(tmp, data.to_yaml)
        File.rename(tmp, path)
      end

      # Hashes merge recursively; arrays and scalars replace.
      def deep_merge(base, patch)
        base.merge(patch) do |_key, old, new|
          (old.is_a?(Hash) && new.is_a?(Hash)) ? deep_merge(old, new) : new
        end
      end

      def stringify(obj)
        case obj
        when Hash then obj.to_h { |k, v| [k.to_s, stringify(v)] }
        when Array then obj.map { |v| stringify(v) }
        else obj
        end
      end
    end
  end
end
