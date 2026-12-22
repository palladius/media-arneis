require "spec_helper"
require "json"
require "arneis/critics"

RSpec.describe Arneis::Critics do
  # Fake runner: captures argv + storyboard JSON, returns canned stdout (no python, no Gemini).
  let(:calls) { [] }
  let(:plot_json) do
    {"scores" => {"hook" => 7}, "per_scene" => [{"scene" => 1, "score" => 6, "verdict" => "bof", "rewrite_demand" => "cut"}],
     "overall" => 7.5, "quote" => "Quelle horreur, but the cake gag works.", "rewrite_demands" => ["Show the cake earlier"]}
  end
  let(:runner) do
    calls_ref = calls
    reply = -> { JSON.generate(plot_json) }
    lambda do |argv|
      sb_path = argv[argv.index("--storyboard") + 1]
      calls_ref << {argv: argv, storyboard: JSON.parse(File.read(sb_path))}
      [reply.call, "", true]
    end
  end
  let(:critics) { described_class.new(runner: runner) }

  let(:card) do
    {id: "idea-abc123", title: "Operazione Torta", logline: "Kids steal the cake", tone: "Action trailer",
     beats: [{title: "Heist", description: "Kids crawl under the table", line: "Via!"},
       {title: "Chase", description: "Dog chases the cake", line: ""}]}
  end

  it "calls util/critics.py plot with a storyboard built from the card (util/critics.py JSON contract)" do
    res = critics.plot(Arneis::Critics.storyboard_from_card(card, theme: "Compleanno"))
    argv = calls.first[:argv]
    expect(argv).to include("plot", "--storyboard")
    expect(argv.any? { |a| a.end_with?("util/critics.py") }).to be true
    sb = calls.first[:storyboard]
    expect(sb["title"]).to eq("Operazione Torta")
    expect(sb["brief"]).to include("Compleanno", "Kids steal the cake")
    expect(sb["scenes"].map { |s| s["scene"] }).to eq([1, 2])
    expect(sb["scenes"].first["description"]).to include("Kids crawl under the table", "Via!")
    expect(res).to include(score: 7.5, verdict: "Quelle horreur, but the cake gag works.")
    expect(res[:rewrite_demands]).to eq(["Show the cake earlier"])
  end

  it "parses JSON even when the script prints noise before it" do
    noisy = described_class.new(runner: ->(_argv) { ["warming up...\n#{JSON.generate(plot_json)}\n", "⚠️ retry", true] })
    expect(noisy.plot({"title" => "x", "scenes" => []})[:score]).to eq(7.5)
  end

  it "raises Critics::Error on script failure or garbage output" do
    failing = described_class.new(runner: ->(_argv) { ["", "boom", false] })
    expect { failing.plot({"title" => "x", "scenes" => []}) }.to raise_error(Arneis::Critics::Error, /boom/)
    garbage = described_class.new(runner: ->(_argv) { ["nope", "", true] })
    expect { garbage.plot({"title" => "x", "scenes" => []}) }.to raise_error(Arneis::Critics::Error)
  end

  it "pre-scores every card with {score, verdict}, tolerating individual failures" do
    n = 0
    flaky = lambda do |_argv|
      n += 1
      (n == 2) ? ["", "quota", false] : [JSON.generate(plot_json), "", true]
    end
    cards = [card, card.merge(id: "idea-2"), card.merge(id: "idea-3")]
    scored = described_class.new(runner: flaky, max_parallel: 1).prescore(cards, theme: "Compleanno")
    expect(scored.size).to eq(3)
    expect(scored[0][:jeanluc]).to eq(score: 7.5, verdict: "Quelle horreur, but the cake gag works.")
    expect(scored[1][:jeanluc][:score]).to be_nil
    expect(scored[1][:jeanluc][:error]).to include("quota")
    expect(scored[2][:id]).to eq("idea-3")
  end

  it "clamps scores into 0..10" do
    plot_json["overall"] = 42
    expect(critics.plot({"title" => "x", "scenes" => []})[:score]).to eq(10.0)
  end

  it "calls util/critics.py clip with video, scene text, critic and optional keyframe" do
    seen = []
    clip_runner = lambda do |argv|
      seen << argv
      [JSON.generate({"mamma" => {"likeness" => 8.0}}), "", true]
    end
    res = described_class.new(runner: clip_runner).clip(video: "/v/x.mp4", scene_text: "hero sips wine", critic: "mamma",
      keyframe: "/nonexistent.png")
    expect(res["mamma"]["likeness"]).to eq(8.0)
    argv = seen.first
    expect(argv).to include("clip", "--video", "/v/x.mp4", "--scene-text", "hero sips wine", "--critic", "mamma")
    expect(argv).not_to include("--keyframe")
  end
end
