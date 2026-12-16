# frozen_string_literal: true

# Arneis::Diction - pronunciation lexicon (data/diction/<lang>.yaml) injected into Veo prompts.
# Veo voices often get Italian word stress wrong ("Zùrigo" instead of "Zurìgo", "tanti àuguri" instead of
# "tanti augùri"): for every quoted dialogue line we spell the line exactly and add explicit stress hints.

require "yaml"

module Arneis
  class Diction
    DATA_DIR = File.expand_path("../../data/diction", __dir__)
    # Straight and typographic quotes around spoken lines.
    QUOTE_RE = /"([^"]{2,300})"|“([^”]{2,300})”|«([^»]{2,300})»/

    Entry = Struct.new(:word, :stressed, :phonetic, :aliases, :wrong, :note, keyword_init: true) do
      def surface_forms
        ([word] + Array(aliases)).map(&:to_s).reject(&:empty?).uniq
      end

      def hint
        h = "\"#{word}\" is pronounced #{phonetic} (#{stressed})"
        h += ", NOT #{wrong.join(" / ")}" unless Array(wrong).empty?
        h
      end
    end

    attr_reader :language, :entries, :voice_direction, :romagnolo_flavour

    def self.load(language = "it", dir: DATA_DIR)
      path = File.join(dir, "#{language}.yaml")
      data = File.exist?(path) ? (YAML.safe_load_file(path) || {}) : {}
      new(language, data)
    end

    def initialize(language, data)
      @language = language
      @voice_direction = data["voice_direction"].to_s.strip
      @romagnolo_flavour = data["romagnolo_flavour"].to_s.strip
      @entries = Array(data["words"]).map do |w|
        Entry.new(word: w["word"].to_s, stressed: w["stressed"].to_s, phonetic: w["phonetic"].to_s,
          aliases: Array(w["aliases"]), wrong: Array(w["wrong"]), note: w["note"])
      end
    end

    # Spoken lines found in a scene description (text inside quotes).
    def self.dialogue_lines(text)
      text.to_s.scan(QUOTE_RE).map { |groups| groups.compact.first.to_s.strip }.reject(&:empty?)
    end

    # Lexicon entries whose word/alias appears in text (accent- and case-insensitive, whole words).
    def matches(text)
      norm = self.class.fold(text)
      entries.select do |e|
        e.surface_forms.any? { |f| norm.match?(/(?<![[:alnum:]])#{Regexp.escape(self.class.fold(f))}(?![[:alnum:]])/) }
      end
    end

    # Prompt block for the Veo prompt enhancer, or nil when the scene has no dialogue.
    def prompt_guidance(text, romagnolo: false)
      lines = self.class.dialogue_lines(text)
      return nil if lines.empty?

      hits = lines.flat_map { |l| matches(l) }.uniq
      out = ["SPOKEN DIALOGUE (keep these lines VERBATIM, in quotes, exactly as written; do not translate, paraphrase " \
        "or add on-screen subtitles):"]
      lines.each { |l| out << "- \"#{l}\"" }
      if italian?(lines)
        voice = voice_direction.empty? ? "Native Italian speaker from Emilia-Romagna, natural Italian prosody." : voice_direction
        out << "VOICE: #{voice}"
        out << "ACCENT FLAVOUR: #{romagnolo_flavour}" if romagnolo && !romagnolo_flavour.empty?
      end
      unless hits.empty?
        out << "PRONUNCIATION (correct word stress, mention it in the prompt): #{hits.map(&:hint).join("; ")}."
      end
      out.join("\n")
    end

    def italian?(lines)
      text = lines.join(" ")
      !matches(text).empty? || self.class.fold(text).match?(/\b(non|che|siamo|tanti|buon|ciao|grazie|il|della|per)\b/)
    end

    def self.fold(text)
      text.to_s.unicode_normalize(:nfd).gsub(/\p{Mn}/, "").downcase.tr("’", "'")
    end
  end
end
