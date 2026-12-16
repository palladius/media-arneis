require "spec_helper"
require "rack/test"
require "tmpdir"
require "fileutils"
require "yaml"
require "json"
require "arneis"
require "arneis/web/server"

RSpec.describe Arneis::Web::RatingRoutes do
  include Rack::Test::Methods

  let(:tmp_out) { Dir.mktmpdir("arneis_rating_test") }
  let(:proj_id) { "20261216_rating" }
  let(:proj_dir) { File.join(tmp_out, proj_id) }
  let(:fake_rater) do
    Class.new do
      attr_reader :calls

      def initialize = @calls = []

      def rate_scene!(dir, num)
        @calls << [:scene, num]
        r = {"video_quality" => 7.1, "audio_quality" => 5.2, "overall" => 6.3, "likeness" => nil, "issues" => [],
             "suggested_feedback" => "Deve dire 'Zurìgo'", "transcript" => {"language" => "it", "text" => "Zùrigo"},
             "model" => "fake", "rated_at" => "2026-12-16T12:00:00Z"}
        Arneis::AvRater.persist_clip!(dir, num, r)
        Arneis::AvRater.refresh_total!(dir)
        r
      end

      def rate_project!(dir)
        @calls << [:project]
        res = {"clips" => [{"scene" => 1, "overall" => 8.4, "video_quality" => 8.5, "audio_quality" => 8.0}], "total" => 8.4}
        Arneis::AvRater.persist_project!(dir, res)
        res
      end
    end.new
  end

  def app
    Arneis::Web::Server
  end

  before do
    Arneis::Web::Server.set(:out_dir, tmp_out)
    Arneis::Web::Server.reset_state!
    described_class.synchronous = true
    rater = fake_rater
    described_class.rater_factory = -> { rater }

    FileUtils.mkdir_p(File.join(proj_dir, "video", "scene_1"))
    FileUtils.mkdir_p(File.join(proj_dir, "video", "scene_2"))
    File.write(File.join(proj_dir, "video", "scene_1", "video.mp4"), "MP4")
    File.write(File.join(proj_dir, ".state.yaml"), {
      "project_title" => "Rating", "status" => "done",
      "scenes" => [
        {"scene" => 1, "description" => "Zurigo", "status" => "verified"},
        {"scene" => 2, "description" => "Cake", "status" => "pending"}
      ]
    }.to_yaml)
  end

  after do
    described_class.synchronous = nil
    described_class.rater_factory = nil
    FileUtils.rm_rf(tmp_out)
  end

  it "rates one scene, persists it and exposes rating per asset + project total in GET /api/projects/:id" do
    post "/api/projects/#{proj_id}/assets/scene_1/rate"
    expect(last_response.status).to eq(202)
    expect(fake_rater.calls).to eq([[:scene, 1]])

    get "/api/projects/#{proj_id}"
    body = JSON.parse(last_response.body)
    a1 = body["assets"].find { |a| a["id"] == "scene_1" }
    expect(a1["rating"]["overall"]).to eq(6.3)
    expect(a1["rating"]["suggested_feedback"]).to include("Zurìgo")
    expect(body["rating"]["total"]).to eq(6.3)
    expect(body["rating_job"]["status"]).to eq("done")
    expect(body["assets"].find { |a| a["id"] == "scene_2" }["rating"]).to be_nil
  end

  it "rejects scenes without a real video and non-scene assets" do
    post "/api/projects/#{proj_id}/assets/scene_2/rate"
    expect(last_response.status).to eq(409)
    post "/api/projects/#{proj_id}/assets/background_music/rate"
    expect(last_response.status).to eq(400)
    post "/api/projects/nope/assets/scene_1/rate"
    expect(last_response.status).to eq(404)
    expect(fake_rater.calls).to be_empty
  end

  it "rates the whole project" do
    post "/api/projects/#{proj_id}/rate"
    expect(last_response.status).to eq(202)
    state = YAML.load_file(File.join(proj_dir, ".state.yaml"))
    expect(state["rating"]["total"]).to eq(8.4)
    expect(state["scenes"][0]["rating"]["overall"]).to eq(8.4)
    expect(state["rating_job"]).to include("status" => "done", "scope" => "project")
  end

  it "records a failed job without crashing" do
    described_class.rater_factory = -> { raise "gemini down" }
    post "/api/projects/#{proj_id}/rate"
    expect(last_response.status).to eq(202)
    state = YAML.load_file(File.join(proj_dir, ".state.yaml"))
    expect(state["rating_job"]).to include("status" => "failed")
    expect(state["rating_job"]["error"]).to include("gemini down")
  end
end
