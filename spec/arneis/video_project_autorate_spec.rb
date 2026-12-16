require "spec_helper"
require "tmpdir"
require "fileutils"
require "yaml"
require "arneis"

RSpec.describe Arneis::VideoProject, "AV auto-rate hook + diction" do
  let(:out) { Dir.mktmpdir("arneis_autorate") }
  let(:project) do
    p = described_class.new("spec/fixtures/video_plan.yaml")
    p.initialize_output(out)
    p
  end
  let(:video) { File.join(out, "video", "scene_1", "video.mp4") }
  let(:fake_rater) do
    Class.new do
      attr_reader :calls

      def initialize(fail: false)
        @fail = fail
        @calls = []
      end

      def rate_clip(**kw)
        @calls << kw
        raise "gemini exploded" if @fail

        {"video_quality" => 8.1, "audio_quality" => 6.2, "overall" => 7.0, "likeness" => nil, "issues" => [],
         "suggested_feedback" => "ok", "transcript" => {"language" => "it", "text" => "ciao"}, "model" => "fake",
         "rated_at" => "2026-12-16T12:00:00Z"}
      end
    end
  end

  around do |ex|
    old = ENV["ARNEIS_AUTORATE"]
    ex.run
  ensure
    old.nil? ? ENV.delete("ARNEIS_AUTORATE") : ENV["ARNEIS_AUTORATE"] = old
    FileUtils.rm_rf(out)
  end

  before do
    FileUtils.mkdir_p(File.dirname(video))
    File.write(video, "MP4")
    project.instance_variable_set(:@dryrun, false)
    allow(Arneis::Config).to receive(:dryrun?).and_return(false)
  end

  def state = YAML.load_file(File.join(out, ".state.yaml"))

  it "rates a verified scene in the background and persists the rating + total" do
    rater = fake_rater.new
    project.av_rater = rater
    project.send(:schedule_autorate, 1, video)
    project.send(:join_rating_threads)
    expect(rater.calls.first[:video]).to eq(video)
    expect(rater.calls.first[:scene_text]).to include("Rubycon logo")
    expect(state["scenes"][0]["rating"]["overall"]).to eq(7.0)
    expect(state["rating"]["total"]).to eq(7.0)
  end

  it "never fails the scene when rating raises" do
    project.av_rater = fake_rater.new(fail: true)
    project.send(:update_scene_status, 1, "verified")
    expect {
      project.send(:schedule_autorate, 1, video)
      project.send(:join_rating_threads)
    }.to output(/rating failed/).to_stderr
    expect(state["scenes"][0]["status"]).to eq("verified")
    expect(state["scenes"][0]["rating"]).to be_nil
  end

  it "is skipped when ARNEIS_AUTORATE=false, in dryrun, or for mock clips" do
    rater = fake_rater.new
    project.av_rater = rater
    ENV["ARNEIS_AUTORATE"] = "false"
    project.send(:schedule_autorate, 1, video)
    ENV["ARNEIS_AUTORATE"] = "true"
    project.instance_variable_set(:@dryrun, true)
    project.send(:schedule_autorate, 1, video)
    project.instance_variable_set(:@dryrun, false)
    File.write("#{video}.mock", "")
    project.send(:schedule_autorate, 1, video)
    project.send(:join_rating_threads)
    expect(rater.calls).to be_empty
  end

  it "injects diction guidance for dialogue lines" do
    g = project.send(:diction_guidance, %(A friend says "Tanti auguri da Zurigo!"))
    expect(g).to include("zoo-REE-go", "Emilia-Romagna", %("Tanti auguri da Zurigo!"))
    expect(project.send(:diction_guidance, "No dialogue here")).to be_nil
  end
end
