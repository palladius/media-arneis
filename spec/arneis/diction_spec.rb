require "spec_helper"
require "arneis/diction"

RSpec.describe Arneis::Diction do
  subject(:diction) { described_class.load("it") }

  it "loads the Italian lexicon with stress and phonetic hints" do
    zurigo = diction.entries.find { |e| e.word == "Zurigo" }
    expect(zurigo.stressed).to eq("Zurìgo")
    expect(zurigo.phonetic).to eq("zoo-REE-go")
    expect(diction.entries.map(&:word)).to include("auguri", "compleanno", "Filo d'Argenta", "Amarone", "Spritz", "Bologna")
  end

  it "extracts quoted dialogue lines (straight, curly and guillemet quotes)" do
    text = %(A man says: "Ciao Zurigo!" then “Tanti auguri” and «Buon compleanno»)
    expect(described_class.dialogue_lines(text)).to eq(["Ciao Zurigo!", "Tanti auguri", "Buon compleanno"])
  end

  it "matches words case- and accent-insensitively, on whole words only" do
    expect(diction.matches("benvenuti a ZURÌGO").map(&:word)).to eq(["Zurigo"])
    expect(diction.matches("tanti augùri, leggenda!").map(&:word)).to contain_exactly("auguri", "leggenda")
    expect(diction.matches("zurighese")).to be_empty
  end

  it "matches multi-word entries and apostrophes" do
    expect(diction.matches("Siamo a Filo d’Argenta").map(&:word)).to include("Filo d'Argenta")
  end

  it "builds prompt guidance with verbatim lines, Emilia-Romagna voice and stress hints" do
    g = diction.prompt_guidance(%(Friends cheer: "Tanti auguri da Zurigo!"))
    expect(g).to include(%("Tanti auguri da Zurigo!"))
    expect(g).to include("Emilia-Romagna")
    expect(g).to include("zoo-REE-go")
    expect(g).to include("ow-GOO-ree")
    expect(g).to include("NOT Zùrigo")
  end

  it "adds the optional Romagnolo flavour only when asked" do
    line = %(He says: "Buon compleanno!")
    expect(diction.prompt_guidance(line)).not_to include("ACCENT FLAVOUR")
    expect(diction.prompt_guidance(line, romagnolo: true)).to include("ACCENT FLAVOUR")
  end

  it "returns nil when there is no spoken dialogue" do
    expect(diction.prompt_guidance("A silent drone shot over Zurigo")).to be_nil
  end

  it "does not add the Italian voice for English-only lines" do
    g = diction.prompt_guidance(%(He shouts: "We flew five thousand miles for this! Let's move!"))
    expect(g).to include("VERBATIM")
    expect(g).not_to include("Emilia-Romagna")
  end
end
