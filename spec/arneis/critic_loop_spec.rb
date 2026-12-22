require "spec_helper"
require "tmpdir"
require "fileutils"
require "yaml"
require "json"
require "arneis/critic_loop"

RSpec.describe Arneis::CriticLoop do
  let(:dir) { Dir.mktmpdir("arneis_critic_loop") }

  after { FileUtils.rm_rf(dir) }

  let(:critics_cfg) do
    {"plot" => {"enabled" => true, "threshold" => 9}, "likeness" => {"enabled" => true, "threshold" => 8.5},
     "graphics" => {"enabled" => false, "threshold" => 8}}
  end

  before do
    File.write(File.join(dir, "torta.yaml"), {
      "apiVersion" => "media-arneis.palladius.it/v1", "kind" => "VideoProject", "metadata" => {"name" => "torta"},
      "spec" => {"project_title" => "Operazione Torta", "scenes" => [
        {"scene" => 1, "title" => "Piano", "description" => "8-second shot: Riccardo plans the heist"},
        {"scene" => 2, "title" => "Fuga", "description" => "8-second shot: the dog runs", "characters" => []}
      ]}
    }.to_yaml)
    File.write(File.join(dir, ".state.yaml"), {
      "project_title" => "Operazione Torta", "status" => "done", "characters" => ["riccardo"],
      "critics" => critics_cfg, "wizard" => {"theme" => "Compleanno", "logline" => "Kids steal the cake"},
      "scenes" => [
        {"scene" => 1, "description" => "8-second shot: Riccardo plans the heist", "status" => "done"},
        {"scene" => 2, "description" => "8-second shot: the dog runs", "characters" => [], "status" => "done"}
      ]
    }.to_yaml)
    [1, 2].each do |n|
      FileUtils.mkdir_p(File.join(dir, "video", "scene_#{n}"))
      File.write(File.join(dir, "video", "scene_#{n}", "video.mp4"), "MP4")
    end
  end

  # Fake critics: plot verdict + scripted likeness per call (no python, no Gemini).
  let(:fake_critics) do
    Class.new do
      attr_reader :plot_calls, :clip_calls
      attr_accessor :likeness_seq, :plot_score

      def initialize
        @plot_calls = []
        @clip_calls = []
        @likeness_seq = [9.0]
        @plot_score = 7.5
      end

      def plot(sb)
        @plot_calls << sb
        {score: plot_score, verdict: "Bof.", rewrite_demands: ["Faster setup"], per_scene: []}
      end

      def clip(video:, scene_text:, critic:, keyframe: nil)
        @clip_calls << {video: video, critic: critic, scene_text: scene_text}
        out = {}
        out["mamma"] = {"likeness" => @likeness_seq.shift || 9.0, "commento" => "Ma chi è?", "correzioni" => ["Make him clean-shaven"]} if %w[mamma both].include?(critic)
        out["jeanluc"] = {"score" => 7, "imagery" => 6, "quote" => "Mon Dieu", "fixes" => ["Steadier camera"]} if %w[jeanluc both].include?(critic)
        out
      end
    end.new
  end

  let(:resumes) { [] }
  let(:feedbacks) { [] }

  def loop_for(max_rounds:, generate:)
    described_class.new(dir, max_rounds: max_rounds, generate: generate, critics: fake_critics,
      resume: ->(d) { resumes << d }, feedback: ->(d, target, prompt) { feedbacks << [d, target, prompt] }, log: StringIO.new)
  end

  it "scores the storyboard with Jean-Luc and logs the verdict" do
    report = loop_for(max_rounds: 1, generate: false).run
    expect(report["plot"]).to include("score" => 7.5, "verdict" => "Bof.", "threshold" => 9, "passed" => false)
    sb = fake_critics.plot_calls.first
    expect(sb["title"]).to eq("Operazione Torta")
    expect(sb["brief"]).to include("Compleanno", "Kids steal the cake")
    expect(sb["scenes"].size).to eq(2)
  end

  it "runs Mamma only on scenes where Riccardo appears and accepts clips above threshold" do
    report = loop_for(max_rounds: 3, generate: false).run
    expect(fake_critics.clip_calls.map { |c| c[:video] }).to eq([File.join(dir, "video", "scene_1", "video.mp4")])
    expect(fake_critics.clip_calls.first[:critic]).to eq("mamma")
    expect(report["scenes"]["scene_1"]).to include("passed" => true, "likeness" => 9.0, "rounds" => 1)
    expect(report["scenes"]["scene_2"]).to include("passed" => true, "skipped" => true)
    expect(resumes).to be_empty
    expect(feedbacks).to be_empty
  end

  it "regenerates failing clips with critic feedback until they pass or the round budget is spent" do
    fake_critics.likeness_seq = [5.0, 6.0, 9.0]
    fake_critics.plot_score = 9.5
    report = loop_for(max_rounds: 3, generate: true).run
    expect(resumes.size).to eq(3) # initial generation + 2 regenerations
    expect(feedbacks.map { |f| f[1] }).to eq(%w[scene_1 scene_1])
    expect(feedbacks.first[2]).to include("Make him clean-shaven")
    expect(report["scenes"]["scene_1"]).to include("passed" => true, "rounds" => 3, "likeness" => 9.0)
    expect(report["status"]).to eq("accepted")
  end

  it "stops at max_rounds and reports the clips that never passed" do
    fake_critics.likeness_seq = [4.0, 4.5]
    report = loop_for(max_rounds: 2, generate: true).run
    expect(resumes.size).to eq(2)
    expect(feedbacks.size).to eq(1)
    expect(report["scenes"]["scene_1"]).to include("passed" => false, "rounds" => 2, "likeness" => 4.5)
    expect(report["status"]).to eq("budget_exhausted")
  end

  it "adds the graphics critic (Jean-Luc imagery) when enabled" do
    critics_cfg["graphics"] = {"enabled" => true, "threshold" => 8}
    state = YAML.load_file(File.join(dir, ".state.yaml"))
    File.write(File.join(dir, ".state.yaml"), state.merge("critics" => critics_cfg).to_yaml)
    report = loop_for(max_rounds: 1, generate: false).run
    expect(fake_critics.clip_calls.map { |c| c[:critic] }).to eq(%w[both jeanluc])
    expect(report["scenes"]["scene_2"]).to include("passed" => false, "imagery" => 6)
  end

  it "persists critics_log.json and state critics_log without clobbering other state keys" do
    loop_for(max_rounds: 1, generate: false).run
    log = JSON.parse(File.read(File.join(dir, "critics_log.json")))
    expect(log["plot"]["score"]).to eq(7.5)
    state = YAML.load_file(File.join(dir, ".state.yaml"))
    expect(state["critics_log"]["status"]).to eq("plot_below_threshold") # plot 7.5 < 9
    expect(state["characters"]).to eq(["riccardo"])
    expect(state["scenes"].size).to eq(2)
  end

  it "keeps going when a critic call fails (logs the error, scene not accepted)" do
    allow(fake_critics).to receive(:clip).and_raise(Arneis::Critics::Error, "quota")
    report = loop_for(max_rounds: 1, generate: false).run
    expect(report["scenes"]["scene_1"]).to include("passed" => false)
    expect(report["scenes"]["scene_1"]["error"]).to include("quota")
  end

  describe "never accepting what was not judged (check 7 regression)" do
    def wipe_videos
      [1, 2].each { |n| FileUtils.rm_f(File.join(dir, "video", "scene_#{n}", "video.mp4")) }
    end

    it "marks scenes without a video as no_video and the run as not accepted, even without an applicable critic" do
      wipe_videos
      report = loop_for(max_rounds: 1, generate: false).run
      expect(report["scenes"]["scene_1"]).to include("passed" => false, "status" => "no_video")
      expect(report["scenes"]["scene_2"]).to include("passed" => false, "status" => "no_video") # no critic applies
      expect(report["status"]).not_to eq("accepted")
      expect(fake_critics.clip_calls).to be_empty
    end

    it "treats mocked videos (video.mp4.mock) as missing" do
      File.write(File.join(dir, "video", "scene_2", "video.mp4.mock"), "MOCK_VEO_VIDEO_FOR: x")
      report = loop_for(max_rounds: 1, generate: false).run
      expect(report["scenes"]["scene_2"]).to include("passed" => false, "status" => "no_video")
    end

    it "auto-accepts a scene with no applicable critic only when a real video exists" do
      report = loop_for(max_rounds: 1, generate: false).run
      expect(report["scenes"]["scene_2"]).to include("passed" => true, "skipped" => true, "status" => "accepted")
    end

    it "fails the run when the plot score is below threshold, even if every clip passes" do
      report = loop_for(max_rounds: 1, generate: false).run # plot 7.5 < 9, clips pass
      expect(report["scenes"].values.all? { |x| x["passed"] }).to be true
      expect(report["status"]).to eq("plot_below_threshold")
      expect(JSON.parse(File.read(File.join(dir, "critics_log.json")))["status"]).to eq("plot_below_threshold")
    end

    it "accepts only when plot passes (or is disabled) and all clips pass" do
      critics_cfg["plot"] = {"enabled" => false, "threshold" => 9}
      state = YAML.load_file(File.join(dir, ".state.yaml"))
      File.write(File.join(dir, ".state.yaml"), state.merge("critics" => critics_cfg).to_yaml)
      expect(loop_for(max_rounds: 1, generate: false).run["status"]).to eq("accepted")
    end

    it "reports no_video as the status when clips are missing" do
      wipe_videos
      critics_cfg["plot"] = {"enabled" => false}
      state = YAML.load_file(File.join(dir, ".state.yaml"))
      File.write(File.join(dir, ".state.yaml"), state.merge("critics" => critics_cfg).to_yaml)
      expect(loop_for(max_rounds: 1, generate: false).run["status"]).to eq("no_video")
    end
  end
end
