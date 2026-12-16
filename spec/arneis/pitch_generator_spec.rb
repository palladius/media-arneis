require "spec_helper"
require "json"
require "arneis/pitch_generator"

RSpec.describe Arneis::PitchGenerator do
  # Fake LLM: records the prompt and returns canned text (no real Gemini calls).
  let(:llm) do
    Class.new do
      attr_reader :prompts, :systems
      attr_accessor :reply

      def initialize(reply)
        @reply = reply
        @prompts = []
        @systems = []
      end

      def generate(prompt, _output_file = nil, system_instruction: nil, **)
        @prompts << prompt
        @systems << system_instruction
        {content: reply.is_a?(Proc) ? reply.call : reply}
      end
    end.new(nil)
  end

  let(:generator) { described_class.new(llm: llm) }

  def card(title, beats: 4, extra: "")
    {
      "title" => title,
      "logline" => "A dad turns 50 and the kids plan a heist #{extra}",
      "tone" => "Action trailer",
      "beats" => (1..beats).map { |i| {"title" => "Beat #{i}", "description" => "Visual action #{i} #{extra}", "line" => "Line #{i}"} }
    }
  end

  def reply_with(cards, wrap: true)
    json = JSON.generate(wrap ? {"cards" => cards} : cards)
    llm.reply = json
  end

  it "returns normalized pitch cards {title, logline, tone, beats: [{title, description, line}]}" do
    reply_with([card("Operazione Torta"), card("Il Grande Cinquanta"), card("Papà Express")])
    cards = generator.generate(theme: "50esimo di papà", tone: ["Action trailer"], languages: ["it"], scenes: 4, cast: [])
    expect(cards.size).to eq(3)
    first = cards.first
    expect(first.keys).to include(:id, :title, :logline, :tone, :beats)
    expect(first[:id]).to match(/\Aidea-[a-z0-9]{6,}\z/)
    expect(first[:beats].size).to eq(4)
    expect(first[:beats].first).to eq(title: "Beat 1", description: "Visual action 1 ", line: "Line 1")
  end

  it "caps to 5 cards and fails when the model returns no usable card" do
    reply_with((1..7).map { |i| card("T#{i}") })
    expect(generator.generate(theme: "x", scenes: 4).size).to eq(5)

    llm.reply = '{"cards": []}'
    expect { generator.generate(theme: "x", scenes: 4) }.to raise_error(Arneis::PitchGenerator::Error)
  end

  it "trims beats to the requested number of scenes and drops cards without beats" do
    reply_with([card("Long", beats: 6), card("Empty", beats: 0), card("Ok", beats: 3)])
    cards = generator.generate(theme: "x", scenes: 3)
    expect(cards.map { |c| c[:title] }).to eq(%w[Long Ok])
    expect(cards.first[:beats].size).to eq(3)
  end

  it "parses robustly: code fences, prose around JSON, bare arrays" do
    llm.reply = "Voilà!\n```json\n#{JSON.generate({"cards" => [card("A"), card("B"), card("C")]})}\n```\nBonne chance"
    expect(generator.generate(theme: "x").size).to eq(3)

    reply_with([card("A"), card("B"), card("C")], wrap: false)
    expect(generator.generate(theme: "x").size).to eq(3)

    llm.reply = "not json at all"
    expect { generator.generate(theme: "x") }.to raise_error(Arneis::PitchGenerator::Error, /JSON/)
  end

  it "strips copyrighted characters, celebrities and brands from every field" do
    reply_with([card("Mr. Bean e Spider-Man", extra: "with a Ferrari, Nutella and Tom Cruise"), card("B"), card("C")])
    c = generator.generate(theme: "x").first
    text = JSON.generate(c)
    %w[Bean Spider-Man Ferrari Nutella Cruise].each { |name| expect(text).not_to include(name) }
    expect(text).to include("red sports car")
  end

  it "builds a prompt with theme, tone, languages, scene count, cast and the content-policy rule" do
    reply_with([card("A"), card("B"), card("C")])
    generator.generate(theme: "Natale in montagna", tone: ["Noir", "Pixar kids"], languages: %w[it en], scenes: 4,
      cast: [{id: "yukihiro", name: "Yukihiro", visual_look: "kind Japanese man with glasses"}])
    prompt = llm.prompts.last
    expect(prompt).to include("Natale in montagna", "Noir", "Pixar kids", "Italian", "English", "4", "Yukihiro", "kind Japanese man")
    expect(llm.systems.last).to match(/never name copyrighted/i)
  end

  it "avoids previously proposed titles on regeneration" do
    reply_with([card("A"), card("B"), card("C")])
    generator.generate(theme: "x", avoid_titles: ["Operazione Torta"])
    expect(llm.prompts.last).to include("Operazione Torta")
  end

  it "uses the catalog text model by default" do
    expect(described_class::DEFAULT_MODEL).to eq(Arneis::ModelCatalog.default_id("text", "gemini-4-hydrogen"))
  end
end
