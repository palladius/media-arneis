require "spec_helper"
require "tmpdir"
require "fileutils"
require "yaml"
require "json"
require "arneis/av_rater"

RSpec.describe Arneis::AvRater do
  let(:dir) { Dir.mktmpdir("arneis_av_rater") }
  let(:clip_json) do
    {
      "video_quality" => 7.84, "audio_quality" => 4.26, "overall" => 5.56, "likeness" => nil,
      "issues" => [{"type" => "pronunciation", "severity" => "high", "timestamp_sec" => 3.2,
                    "quote" => "Zùrigo", "fix" => "Zurìgo"}],
      "transcript" => {"language" => "it", "text" => "Benvenuti a Zùrigo"},
      "suggested_feedback" => "La voce dice 'Zùrigo': deve dire 'Zurìgo'",
      "model" => "gemini-4-neon", "rated_at" => "2026-12-16T12:00:00+00:00"
    }
  end
  let(:calls) { [] }
  let(:runner) do
    lambda do |argv, timeout|
      calls << [argv, timeout]
      if argv.include?("project")
        out = {"clips" => [clip_json.merge("scene" => 1, "video" => "video/scene_1/video.mp4"),
          clip_json.merge("scene" => 2, "overall" => 8.9)],
               "montage" => clip_json.merge("overall" => 7.0, "video" => "final.mp4"), "total" => 6.94,
               "rated_at" => "2026-12-16T12:00:00+00:00"}
        ["uv noise\n#{JSON.generate(out)}", "", true]
      else
        [JSON.generate(clip_json), "", true]
      end
    end
  end
  subject(:rater) { described_class.new(runner: runner, timeout: 30) }

  before do
    FileUtils.mkdir_p(File.join(dir, "video", "scene_1"))
    File.write(File.join(dir, "video", "scene_1", "video.mp4"), "MP4")
    File.write(File.join(dir, ".state.yaml"), {
      "status" => "done",
      "scenes" => [
        {"scene" => 1, "description" => %(He says "Ciao Zurigo"), "status" => "verified"},
        {"scene" => 2, "description" => "Cake", "status" => "verified"}
      ]
    }.to_yaml)
  end

  after { FileUtils.rm_rf(dir) }

  it "shells out with an argv array (no shell) and parses + normalizes the JSON" do
    r = rater.rate_clip(video: "x.mp4", scene_text: "Tanti auguri; rm -rf /", language: "it")
    argv, timeout = calls.first
    expect(argv).to include("clip", "--video", "x.mp4", "--scene-text", "Tanti auguri; rm -rf /", "--language", "it")
    expect(argv.last(2)).to eq(["--language", "it"])
    expect(timeout).to eq(30)
    expect(r["video_quality"]).to eq(7.8)
    expect(r["audio_quality"]).to eq(4.3)
    expect(r["overall"]).to eq(5.6)
    expect(r["likeness"]).to be_nil
    expect(r["issues"].first["quote"]).to eq("Zùrigo")
  end

  it "raises a clear error when the script fails" do
    bad = described_class.new(runner: ->(_a, _t) { ["", "boom", false] })
    expect { bad.rate_clip(video: "x.mp4", scene_text: "s") }.to raise_error(Arneis::AvRater::Error, /boom/)
  end

  it "raises when the output has no JSON" do
    bad = described_class.new(runner: ->(_a, _t) { ["nothing here", "", true] })
    expect { bad.rate_clip(video: "x.mp4", scene_text: "s") }.to raise_error(Arneis::AvRater::Error, /no JSON/)
  end

  it "rates a scene and persists scenes[i].rating plus the project total" do
    rater.rate_scene!(dir, 1)
    state = YAML.load_file(File.join(dir, ".state.yaml"))
    rating = state["scenes"][0]["rating"]
    expect(rating.keys).to match_array(described_class::RATING_KEYS)
    expect(rating["overall"]).to eq(5.6)
    expect(rating["suggested_feedback"]).to include("Zurìgo")
    expect(state["scenes"][0]["status"]).to eq("verified")
    expect(state["rating"]["total"]).to eq(5.6)
    expect(calls.first[0]).to include("--scene-text", %(He says "Ciao Zurigo"))
  end

  it "refuses to rate a scene without a real video" do
    expect { rater.rate_scene!(dir, 2) }.to raise_error(Arneis::AvRater::Error, /no video/)
  end

  it "rates a project and persists every clip, the montage and the total" do
    rater.rate_project!(dir)
    state = YAML.load_file(File.join(dir, ".state.yaml"))
    expect(state["scenes"].map { |s| s.dig("rating", "overall") }).to eq([5.6, 8.9])
    expect(state["rating"]["total"]).to eq(6.9)
    expect(state["rating"]["montage"]["overall"]).to eq(7.0)
  end

  describe ".total" do
    it "is 0.7*mean + 0.3*min, blended 75/25 with the montage, one decimal" do
      expect(described_class.total([8.0, 6.0])).to eq(6.7)
      expect(described_class.total([8.0, 6.0], 9.0)).to eq(7.3)
      expect(described_class.total([], 7.26)).to eq(7.3)
      expect(described_class.total([nil])).to be_nil
    end
  end

  describe ".score" do
    it "clamps to 0..10 and rounds to one decimal" do
      expect(described_class.score(11)).to eq(10.0)
      expect(described_class.score(-1)).to eq(0.0)
      expect(described_class.score("7.26")).to eq(7.3)
      expect(described_class.score("n/a")).to be_nil
    end
  end

  describe ".autorate_enabled?" do
    around do |ex|
      old = ENV["ARNEIS_AUTORATE"]
      ex.run
    ensure
      old.nil? ? ENV.delete("ARNEIS_AUTORATE") : ENV["ARNEIS_AUTORATE"] = old
    end

    it "defaults to true and can be disabled" do
      ENV.delete("ARNEIS_AUTORATE")
      expect(described_class.autorate_enabled?).to be true
      ENV["ARNEIS_AUTORATE"] = "false"
      expect(described_class.autorate_enabled?).to be false
    end
  end
end
