# Arneis::Character - Model for character data.

require "yaml"
require "date"

module Arneis
  class Character
    CHARACTERS_DIR = File.expand_path("../../data/characters", __dir__)
    # Nano Banana handles several refs well; more than ~6 per person adds latency without gains.
    MAX_CONSISTENCY_IMAGES = 6
    IMAGE_GLOB = "*.{png,jpg,jpeg,webp,PNG,JPG,JPEG,WEBP}"
    # Hard identity facts that must survive any prompt rewrite (beyond the YAML visual_look).
    DEFAULT_IDENTITY_NOTES = {
      "riccardo" => "CLEAN-SHAVEN face: absolutely no beard, no mustache, no stubble."
    }.freeze

    attr_reader :name, :nickname, :surname, :personality, :visual_look, :consistency_images_dir, :id, :emoji, :nationality_emoji

    def self.all
      # Case 1: data/characters/*.yaml
      # Case 2: data/characters/*/character.yaml
      files = Dir.glob(File.join(CHARACTERS_DIR, "*.yaml")) +
        Dir.glob(File.join(CHARACTERS_DIR, "*/character.yaml"))
      files.uniq.map do |file|
        new(file)
      end.sort_by(&:name)
    end

    def self.find(name_or_nickname)
      all.find do |c|
        c.name&.downcase == name_or_nickname.downcase ||
          c.nickname&.downcase == name_or_nickname.downcase ||
          c.id.downcase == name_or_nickname.downcase
      end
    end

    attr_reader :yaml_path

    def initialize(yaml_path)
      @yaml_path = yaml_path
      @data = YAML.load_file(yaml_path, permitted_classes: [Date, Time])
      @name = @data["name"]
      @surname = @data["surname"]
      @nickname = @data["nickname"]
      @personality = @data["personality"]
      @visual_look = @data["visual_look"]
      @consistency_images_dir = @data["consistency_images"]
      @emoji = @data["emoji"] || "👤"
      @nationality_emoji = @data["nationality_emoji"] ||
        case @data["nationality"]&.downcase
        when /ital/ then "🇮🇹"
        when /french/, /france/ then "🇫🇷"
        when /american/, /usa/, /united states/ then "🇺🇸"
        when /south african/, /south africa/ then "🇿🇦"
        when /japan/ then "🇯🇵"
        when /swiss/, /switzerland/ then "🇨🇭"
        else "🌍"
        end

      @id = if yaml_path.end_with?("character.yaml")
        File.basename(File.dirname(yaml_path))
      else
        File.basename(yaml_path, ".yaml")
      end
    end

    def full_name
      [@name, @surname].compact.join(" ")
    end

    def prompt_context
      ctx = "Character Name: #{name}. Personality: #{personality}. Visual Look: #{visual_look}"
      notes = identity_notes
      notes ? "#{ctx}. Identity: #{notes}" : ctx
    end

    # Non-negotiable identity constraints (e.g. Riccardo is always clean-shaven).
    def identity_notes
      notes = @data["identity_notes"].to_s.strip
      notes = DEFAULT_IDENTITY_NOTES[id].to_s if notes.empty?
      notes.empty? ? nil : notes
    end

    def image_count
      consistency_images.count
    end

    def reference_image
      consistency_images.sample
    end

    def all_reference_images
      consistency_images
    end

    # Reference photos for character consistency: deterministic (sorted) and capped.
    def consistency_images(limit: MAX_CONSISTENCY_IMAGES)
      images = raw_consistency_images.sort_by { |f| File.basename(f) }
      limit ? images.first(limit) : images
    end

    private

    def raw_consistency_images
      if id == "riccardo"
        # Check portable skill asset paths first, then fall back to local character folder
        candidate_bases = [
          File.expand_path("~/.gemini/config/skills/nano-banana-ricc/assets/riccardo"),
          File.expand_path("~/.gemini/extensions/palladius-public-goodies/skills/nano-banana-ricc/assets/riccardo")
        ]
        ricc_files = %w[
          ricc-pineapple-pizza.png
          riccardosouthafrica.png
          ricc-za-lake.png
          ricc-za-view-with-kids.png
          ricc-za-wine-tasting.png
          ricc-google-switzerland.png
        ]
        candidate_bases.each do |base|
          found = ricc_files.map { |f| File.join(base, f) }.select { |f| File.exist?(f) }
          return found unless found.empty?
        end
      end

      return [] unless @consistency_images_dir
      # If relative to YAML path (starts with .)
      base_dir = @yaml_path.end_with?("character.yaml") ? File.dirname(@yaml_path) : CHARACTERS_DIR
      dir = File.expand_path(@consistency_images_dir, base_dir)

      return [] unless Dir.exist?(dir)
      # Get images but exclude hidden files
      Dir.glob(File.join(dir, IMAGE_GLOB)).uniq.reject { |f| File.basename(f).start_with?(".") }
    end
  end
end
