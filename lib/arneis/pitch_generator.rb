# frozen_string_literal: true

# Arneis::PitchGenerator - "pulsantiera idee di trama": turns a theme + tone + cast into 3-5 pitch cards
# ({title, logline, tone, beats: [{title, description, line}]}) for the New Project wizard.

require "json"
require "securerandom"
require_relative "model_catalog"

module Arneis
  class PitchGenerator
    class Error < StandardError; end

    DEFAULT_MODEL = ModelCatalog.default_id("text", "gemini-4-hydrogen")
    MIN_CARDS = 3
    MAX_CARDS = 5
    LANGUAGE_NAMES = {"it" => "Italian", "en" => "English"}.freeze

    # Copyrighted characters, celebrities and brands -> generic descriptions (Veo content-policy lesson).
    # Longest names first so "Mr. Bean" wins over "Bean".
    GENERIC_REPLACEMENTS = {
      "Mr. Bean" => "a clumsy silent-comedy gentleman",
      "Mr Bean" => "a clumsy silent-comedy gentleman",
      "Rowan Atkinson" => "a rubber-faced comedian",
      "Spider-Man" => "a masked wall-climbing hero",
      "Spiderman" => "a masked wall-climbing hero",
      "Batman" => "a caped night-time vigilante",
      "Superman" => "a caped flying hero",
      "Iron Man" => "an armored inventor hero",
      "Darth Vader" => "a dark armored villain",
      "Star Wars" => "a space-opera saga",
      "Harry Potter" => "a young wizard with round spectacles",
      "Hogwarts" => "a castle school of magic",
      "James Bond" => "a suave secret agent",
      "007" => "a suave secret agent",
      "Mission Impossible" => "a high-stakes spy mission",
      "Mission: Impossible" => "a high-stakes spy mission",
      "The Expendables" => "a squad of veteran action heroes",
      "Expendables" => "a squad of veteran action heroes",
      "Indiana Jones" => "a whip-cracking archaeologist adventurer",
      "Tom Cruise" => "a daring action star",
      "Sylvester Stallone" => "a muscular veteran action star",
      "Arnold Schwarzenegger" => "a towering bodybuilder action star",
      "Mickey Mouse" => "a cheerful cartoon mouse",
      "Pikachu" => "a small yellow electric creature",
      "Super Mario" => "a mustached cartoon plumber",
      "Mario Bros" => "a mustached cartoon plumber",
      "Shrek" => "a grumpy green ogre",
      "Minions" => "little yellow goggle-wearing helpers",
      "Elsa" => "an ice-powered princess",
      "Frozen" => "an ice-kingdom fairy tale",
      "Marvel" => "comic-book",
      "Disney" => "fairy-tale",
      "Pixar" => "3D-animated",
      "LEGO" => "toy brick",
      "Lego" => "toy brick",
      "Ferrari" => "red sports car",
      "Lamborghini" => "exotic sports car",
      "Coca-Cola" => "fizzy cola",
      "Nutella" => "chocolate hazelnut spread",
      "McDonald's" => "fast-food",
      "iPhone" => "smartphone",
      "Netflix" => "streaming"
    }.freeze
    GENERIC_RE = Regexp.union(
      GENERIC_REPLACEMENTS.keys.sort_by { |k| -k.size }.map { |k| /(?<![\p{L}\d])#{Regexp.escape(k)}(?![\p{L}\d])/i }
    )

    SYSTEM_INSTRUCTION = <<~SYS
      You are a witty, efficient trailer writer for short AI-generated family videos (N scenes x 8 seconds).
      Each scene is ONE 8-second shot for an AI video model: one clear visual action plus at most one short line of
      dialogue or voice-over. Keep beats filmable, concrete and visual; setup -> escalation -> payoff.
      Never name copyrighted characters, celebrities, franchises or brands: describe them generically instead
      (e.g. "a clumsy silent-comedy gentleman", "a red sports car").
      Reply with STRICT JSON only, no prose.
    SYS

    attr_reader :model

    def initialize(llm: nil, model: nil)
      @model = model || DEFAULT_MODEL
      @llm = llm
    end

    # Returns 1..MAX_CARDS normalized cards (asks for `count`, 3-5). Raises Error when nothing usable comes back.
    def generate(theme:, tone: [], languages: ["it"], scenes: 4, cast: [], count: 4, avoid_titles: [])
      count = count.to_i.clamp(MIN_CARDS, MAX_CARDS)
      scenes = scenes.to_i.clamp(1, 12)
      prompt = build_prompt(theme: theme, tone: Array(tone), languages: Array(languages), scenes: scenes,
        cast: Array(cast), count: count, avoid_titles: Array(avoid_titles))
      resp = llm.generate(prompt, system_instruction: SYSTEM_INSTRUCTION)
      raw = parse_json(resp.is_a?(Hash) ? resp[:content].to_s : resp.to_s)
      list = raw.is_a?(Hash) ? (raw["cards"] || raw["ideas"] || raw["pitches"]) : raw
      raise Error, "Gemini JSON has no cards array" unless list.is_a?(Array)

      cards = list.filter_map { |c| normalize_card(c, scenes) }.first(MAX_CARDS)
      raise Error, "Gemini returned no usable pitch card" if cards.empty?

      cards
    end

    def build_prompt(theme:, tone:, languages:, scenes:, cast:, count:, avoid_titles: [])
      langs = languages.map { |l| LANGUAGE_NAMES.fetch(l.to_s, l.to_s) }
      langs = ["Italian"] if langs.empty?
      cast_lines = cast.map { |c| cast_line(c) }.reject(&:empty?)
      <<~PROMPT
        Propose #{count} DIFFERENT pitch ideas for a short video trailer.

        THEME / OCCASION: #{theme.to_s.strip}
        TONE: #{tone.empty? ? "your choice (vary it across ideas)" : tone.join(", ")}
        NUMBER OF SCENES: #{scenes} (each exactly one 8-second shot)
        LANGUAGE for titles, loglines and dialogue lines: #{langs.join(" + ")}#{" (mix both naturally)" if langs.size > 1}
        CAST (real people, describe them only through these traits, never invent famous lookalikes):
        #{cast_lines.empty? ? "- no specific people: scenes may be people-free or feature generic extras" : cast_lines.join("\n")}
        #{"AVOID these already-proposed titles/ideas: #{avoid_titles.join("; ")}" unless avoid_titles.empty?}

        Return JSON: {"cards": [{"title": "...", "logline": "one sentence", "tone": "...",
          "beats": [{"title": "short beat title", "description": "the single 8s visual action, concrete",
                     "line": "one short dialogue or VO line (may be empty)"}]}]}
        Every card must have exactly #{scenes} beats.
      PROMPT
    end

    private

    def llm
      @llm ||= begin
        require_relative "../arneis" unless defined?(Arneis::Generator::Gemini)
        Arneis::Generator::Gemini.new(model: @model)
      end
    end

    def cast_line(c)
      if c.is_a?(Hash)
        h = c.transform_keys(&:to_s)
        name = h["name"] || h["id"]
        look = h["visual_look"].to_s.strip.gsub(/\s+/, " ")
        "- #{name}#{": #{look[0, 300]}" unless look.empty?}"
      else
        "- #{c}"
      end
    end

    def parse_json(text)
      t = text.to_s.strip
      t = t.sub(/\A.*?```(?:json)?\s*/m, "").sub(/```.*\z/m, "") if t.include?("```")
      JSON.parse(t)
    rescue JSON::ParserError
      start = t.index(/[\[{]/)
      stop = t.rindex(/[\]}]/)
      raise Error, "Gemini did not return valid JSON" unless start && stop && stop > start

      begin
        JSON.parse(t[start..stop])
      rescue JSON::ParserError
        raise Error, "Gemini did not return valid JSON"
      end
    end

    def normalize_card(c, scenes)
      return nil unless c.is_a?(Hash)

      beats = Array(c["beats"] || c["scenes"]).filter_map do |b|
        next unless b.is_a?(Hash)

        desc = clean(b["description"] || b["action"])
        next if desc.empty?

        {title: clean(b["title"]), description: desc, line: clean(b["line"] || b["dialogue"])}
      end.first(scenes)
      title = clean(c["title"])
      return nil if beats.empty? || title.empty?

      {id: "idea-#{SecureRandom.hex(4)}", title: title, logline: clean(c["logline"]), tone: clean(c["tone"]), beats: beats}
    end

    def clean(value)
      value.to_s.gsub(GENERIC_RE) { |m| generic_for(m) }
    end

    def generic_for(match)
      GENERIC_REPLACEMENTS.find { |k, _| k.casecmp?(match) }&.last || "something generic"
    end
  end
end
