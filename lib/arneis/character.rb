# Arneis::Character - Model for character data.

require "yaml"
require "date"
require "open3"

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

    REPO_ROOT = File.expand_path("../..", __dir__)
    # Colon-separated list of private character dirs; replaces auto-discovery (and wins id collisions).
    PRIVATE_DIR_ENV = "ARNEIS_PRIVATE_CHARACTERS_DIR"
    GPRISM_REL_DIR = File.join(".git-privatize", "data", "characters")

    # Public characters (data/characters) and, with include_private, gprism private ones (ids only, files stay put).
    def self.all(include_private: false)
      publics = load_dir(CHARACTERS_DIR)
      return sort_chars(publics) unless include_private

      untracked = untracked_public_ids
      publics.each { |c| c.mark_private! if untracked.include?(c.id) }
      by_id = publics.to_h { |c| [c.id, c] }
      explicit = explicit_private_dirs?
      private_characters.each do |pc|
        existing = by_id[pc.id]
        if existing.nil?
          by_id[pc.id] = pc
        elsif explicit && !existing.private?
          by_id[pc.id] = pc
        elsif !existing.private?
          warn_collision(pc)
        end
      end
      sort_chars(by_id.values)
    end

    def self.find(name_or_nickname, include_private: false)
      needle = name_or_nickname.to_s.downcase
      all(include_private: include_private).find do |c|
        c.name&.downcase == needle || c.nickname&.downcase == needle || c.id.downcase == needle
      end
    end

    # Directories holding private characters: ARNEIS_PRIVATE_CHARACTERS_DIR if set, else the main checkout's
    # .git-privatize/data/characters (gprism symlink) and its gitignored data/characters dirs.
    def self.private_dirs(from: REPO_ROOT)
      env = ENV[PRIVATE_DIR_ENV].to_s.strip
      unless env.empty?
        return env.split(File::PATH_SEPARATOR).map { |d| File.expand_path(d) }.select { |d| Dir.exist?(d) }
      end

      main = main_checkout_dir(from: from)
      return [] unless main

      dirs = [File.join(main, GPRISM_REL_DIR)]
      main_chars = File.join(main, "data", "characters")
      dirs << main_chars unless same_dir?(main_chars, File.join(from, "data", "characters"))
      dirs.select { |d| Dir.exist?(d) }.uniq { |d| File.realpath(d) }
    end

    # Characters loaded from private_dirs, flagged private. Git-tracked dirs of the main data/characters are public.
    def self.private_characters(from: REPO_ROOT)
      seen = {}
      private_dirs(from: from).each do |dir|
        tracked = tracked_ids_in_main_data_dir(dir, from)
        load_dir(dir, is_private: true).each do |c|
          next if tracked.include?(c.id) || seen.key?(c.id)

          seen[c.id] = c
        end
      end
      seen.values
    end

    # Main checkout root (parent of the common .git), also when called from a git worktree; nil outside git.
    def self.main_checkout_dir(from: REPO_ROOT)
      out, status = Open3.capture2("git", "-C", from.to_s, "rev-parse", "--path-format=absolute", "--git-common-dir", err: File::NULL)
      return nil unless status.success?

      common = out.strip
      common.empty? ? nil : File.dirname(common)
    rescue Errno::ENOENT
      nil
    end

    # Ids in data/characters that git does not track (gitignored family dirs in the main checkout).
    def self.untracked_public_ids
      return [] unless Dir.exist?(CHARACTERS_DIR)

      tracked = git_tracked_ids(REPO_ROOT, "data/characters")
      return [] unless tracked

      Dir.children(CHARACTERS_DIR).select { |e| File.directory?(File.join(CHARACTERS_DIR, e)) && !tracked.include?(e) }
    end

    def self.explicit_private_dirs?
      !ENV[PRIVATE_DIR_ENV].to_s.strip.empty?
    end

    def self.load_dir(dir, is_private: false)
      return [] unless Dir.exist?(dir)

      files = Dir.glob(File.join(dir, "*.yaml")) + Dir.glob(File.join(dir, "*/character.yaml"))
      files.uniq.filter_map do |file|
        new(file, is_private: is_private)
      rescue => e
        warn "⚠️  [Character] Skipping #{File.basename(File.dirname(file))}: #{e.class}" if is_private
        raise unless is_private
      end
    end

    def self.sort_chars(chars)
      chars.sort_by { |c| (c.name || c.id).to_s }
    end

    def self.same_dir?(a, b)
      Dir.exist?(a) && Dir.exist?(b) && File.realpath(a) == File.realpath(b)
    end

    def self.tracked_ids_in_main_data_dir(dir, from)
      main = main_checkout_dir(from: from)
      return Set.new unless main && same_dir?(dir, File.join(main, "data", "characters"))

      git_tracked_ids(main, "data/characters") || Set.new
    end

    def self.git_tracked_ids(repo, rel_dir)
      out, status = Open3.capture2("git", "-C", repo, "ls-files", "--", rel_dir, err: File::NULL)
      return nil unless status.success?

      out.lines.filter_map { |l| l.strip.delete_prefix("#{rel_dir}/").split("/", 2).first }.to_set
    rescue Errno::ENOENT
      nil
    end

    def self.warn_collision(pc)
      @warned_collisions ||= Set.new
      return unless @warned_collisions.add?(pc.id)

      warn "⚠️  [Character] Private character '#{pc.id}' collides with a public one: keeping the public " \
        "(set #{PRIVATE_DIR_ENV} to prefer private)."
    end

    def self.reset_warnings!
      @warned_collisions = nil
    end

    private_class_method :load_dir, :sort_chars, :same_dir?, :tracked_ids_in_main_data_dir, :git_tracked_ids, :warn_collision

    attr_reader :yaml_path

    def initialize(yaml_path, is_private: false)
      @yaml_path = yaml_path
      @private = is_private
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

    # True for gprism / gitignored family characters: never served off-localhost, never copied into the repo.
    def private?
      @private
    end

    def mark_private!
      @private = true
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
