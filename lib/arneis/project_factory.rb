# frozen_string_literal: true

# Arneis::ProjectFactory - turns a New-Project-Wizard draft into a ready-to-run VideoProject:
# spec YAML (validated by Schema::VideoProjectContract) + a resumable .state.yaml carrying cast, models,
# budget and critics config. Private characters are referenced by id only (no files copied).

require "yaml"
require "fileutils"
require "tmpdir"
require_relative "model_catalog"
require_relative "schema"
require_relative "budget"

module Arneis
  class ProjectFactory
    class Invalid < StandardError
      attr_reader :errors

      def initialize(message, errors = {})
        super(message)
        @errors = errors
      end
    end

    API_VERSION = "media-arneis.palladius.it/v1"
    TRANSLIT = {"à" => "a", "á" => "a", "â" => "a", "ä" => "a", "è" => "e", "é" => "e", "ê" => "e", "ë" => "e",
                "ì" => "i", "í" => "i", "î" => "i", "ï" => "i", "ò" => "o", "ó" => "o", "ô" => "o", "ö" => "o",
                "ù" => "u", "ú" => "u", "û" => "u", "ü" => "u", "ç" => "c", "ñ" => "n", "ß" => "ss"}.freeze

    # Returns {slug:, spec: <VideoProject hash>, state_extras: <hash merged into .state.yaml>}. Raises Invalid.
    def self.build(draft)
      new(draft).build
    end

    # Writes out_dir/<YYYYmmdd_HHMMSS>_<slug>/ (spec YAML + .state.yaml). Never overwrites an existing folder.
    def self.create!(draft, out_dir:, now: Time.now)
      built = build(draft)
      project_id = unique_project_id(out_dir, "#{now.strftime("%Y%m%d_%H%M%S")}_#{built[:slug]}")
      dir = File.join(out_dir, project_id)
      yaml_name = "#{built[:slug]}.yaml"

      Dir.mktmpdir("arneis_factory") do |tmp|
        tmp_yaml = File.join(tmp, yaml_name)
        File.write(tmp_yaml, built[:spec].to_yaml)
        project = VideoProject.new(tmp_yaml) # hydrates + validates exactly like `arnectl apply`
        project.initialize_output(dir)       # copies the YAML in and writes the initial .state.yaml
      end

      state_file = File.join(dir, ".state.yaml")
      state = YAML.load_file(state_file) || {}
      state["original_command"] = "arneis-studio wizard (draft #{draft["id"]})"
      File.write(state_file, state.merge(built[:state_extras]).to_yaml)
      {project_id: project_id, dir: dir, yaml: File.join(dir, yaml_name), slug: built[:slug]}
    end

    def self.unique_project_id(out_dir, base)
      id = base
      n = 2
      while File.exist?(File.join(out_dir, id))
        id = "#{base}-#{n}"
        n += 1
      end
      id
    end

    def self.slugify(text)
      s = text.to_s.downcase.gsub(/[#{TRANSLIT.keys.join}]/o) { |c| TRANSLIT[c] }
      s = s.gsub(/[^a-z0-9]+/, "-").gsub(/\A-+|-+\z/, "")[0, 48].to_s.gsub(/-+\z/, "")
      s.empty? ? "wizard-project" : s
    end

    def initialize(draft)
      @d = draft || {}
      @picked = @d["picked_idea"].is_a?(Hash) ? @d["picked_idea"] : nil
    end

    def build
      beats = storyboard
      raise Invalid, "Draft has no storyboard: pick an idea or write the scenes first" if beats.empty?

      title = [@d["title"], @picked&.dig("title"), @d["theme"]].map { |t| t.to_s.strip }.find { |t| !t.empty? }
      raise Invalid, "Draft needs a title or theme" unless title

      slug = self.class.slugify(title)
      spec = {
        "apiVersion" => API_VERSION,
        "kind" => "VideoProject",
        "metadata" => {
          "name" => slug,
          "template" => "VideoProject",
          "labels" => {"created-by" => "arneis-wizard"},
          "annotations" => {"arneis/draft-id" => @d["id"].to_s}
        },
        "spec" => project_spec(title, slug, beats)
      }
      result = Schema::VideoProjectContract.new.call(spec)
      raise Invalid.new("Generated spec is invalid: #{result.errors.to_h}", result.errors.to_h) unless result.success?

      {slug: slug, spec: spec, state_extras: state_extras}
    end

    private

    def project_spec(title, slug, beats)
      cast = Array(@d["cast"]).map(&:to_s)
      style = @d["style"].is_a?(Hash) ? @d["style"] : {}
      s = {
        "project_title" => title,
        "output_filename" => "#{slug}.mp4",
        "characters" => cast,
        "scenes" => beats.each_with_index.map { |b, i| scene_entry(b, i + 1) }
      }
      s["trailer_title"] = @d["trailer_title"] unless @d["trailer_title"].to_s.strip.empty?
      s["trailer_subtitle"] = @d["trailer_subtitle"] unless @d["trailer_subtitle"].to_s.strip.empty?
      s["end_text"] = @d["end_text"] if @d.key?("end_text") && !@d["end_text"].nil?
      music = music_prompt
      s["background_music"] = {"prompt" => music} if music
      s["music_volume"] = style["music_volume"].to_f if style["music_volume"].is_a?(Numeric)
      s["transition_sec"] = style["transition_sec"].to_f if style["transition_sec"].is_a?(Numeric)
      s["aspect_ratio"] = @d["aspect_ratio"] if @d["aspect_ratio"]
      s["languages"] = Array(@d["languages"]) unless Array(@d["languages"]).empty?
      s
    end

    # Edited storyboard wins over the picked pitch card; capped at the requested scene count.
    def storyboard
      raw = Array(@d["storyboard"]).select { |b| b.is_a?(Hash) }
      raw = Array(@picked&.dig("beats")).select { |b| b.is_a?(Hash) } if raw.empty?
      raw = raw.reject { |b| b["description"].to_s.strip.empty? }
      max = @d["scenes"].to_i
      max.positive? ? raw.first(max) : raw
    end

    def scene_entry(beat, num)
      desc = beat["description"].to_s.strip
      desc = "8-second shot: #{desc}" unless desc.downcase.start_with?("8-second")
      line = beat["line"].to_s.strip
      desc = "#{desc} Dialogue: \"#{line}\"" unless line.empty?
      entry = {"scene" => num, "title" => beat["title"].to_s.strip, "description" => desc}
      entry.delete("title") if entry["title"].empty?
      chars = scene_characters(beat, num)
      entry["characters"] = chars unless chars.nil?
      entry
    end

    # nil = whole cast (default); [] = nobody (text-to-video); list = override.
    def scene_characters(beat, num)
      return Array(beat["characters"]).map(&:to_s) if beat.key?("characters")

      sc = @d["scene_cast"]
      list = case sc
      when Hash then sc[num.to_s] || sc[num]
      when Array then sc[num - 1]
      end
      list.nil? ? nil : Array(list).map(&:to_s)
    end

    def music_prompt
      m = @d["background_music"]
      prompt = m.is_a?(Hash) ? m["prompt"] : m
      prompt.to_s.strip.empty? ? nil : prompt.to_s.strip
    end

    def state_extras
      models = (@d["models"].is_a?(Hash) ? @d["models"] : {}).transform_keys(&:to_s).compact
      models["keyframe"] ||= models["image"] if models["image"]
      {
        "characters" => Array(@d["cast"]).map(&:to_s),
        "models" => models,
        "budget" => (@d["budget"].is_a?(Hash) ? @d["budget"] : {}).merge(budget_estimate),
        "critics" => @d["critics"].is_a?(Hash) ? @d["critics"] : {},
        "wizard" => {
          "draft_id" => @d["id"].to_s,
          "theme" => @d["theme"].to_s,
          "logline" => @picked&.dig("logline").to_s,
          "tone" => Array(@d["tone"]),
          "languages" => Array(@d["languages"]),
          "created_at" => Time.now.utc.iso8601
        }
      }
    end

    def budget_estimate
      est = Budget.for_draft(@d)
      {"estimate_usd" => est[:max_total_usd], "first_pass_usd" => est[:first_pass_usd]}
    end
  end
end
