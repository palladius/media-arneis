require "spec_helper"
require "rack/test"
require "tmpdir"
require "fileutils"
require "yaml"
require "json"
require "arneis"
require "arneis/web/server"

RSpec.describe Arneis::Web::Server do
  include Rack::Test::Methods

  let(:tmp_out) { Dir.mktmpdir("arneis_web_test") }
  let(:proj_id) { "20261201_120000_dragon" }
  let(:proj_dir) { File.join(tmp_out, proj_id) }

  def app
    Arneis::Web::Server
  end

  before do
    Arneis::Web::Server.set(:out_dir, tmp_out)
    Arneis::Web::Server.reset_state!

    FileUtils.mkdir_p(File.join(proj_dir, "video", "scene_1"))
    FileUtils.mkdir_p(File.join(proj_dir, "video", "scene_2"))
    File.write(File.join(proj_dir, "video", "scene_1", "video.mp4"), "VIDEO_BYTES_1")
    File.write(File.join(proj_dir, "video", "scene_2", "video.mp4"), "VIDEO_BYTES_2")
    File.write(File.join(proj_dir, "video", "scene_1", "video.mp4.asset.json"), JSON.generate({cost_usd: 4.0, model: "veo-3.0-generate-001", eval_riccardo: {score: 9}}))

    File.write(File.join(proj_dir, "dragon.yaml"), {
      "apiVersion" => "media-arneis.palladius.it/v1",
      "kind" => "VideoProject",
      "metadata" => {"name" => "dragon", "template" => "VideoProject"},
      "spec" => {
        "project_title" => "Dragon Adventure",
        "scenes" => [
          {"scene" => 1, "description" => "Sunny castle"},
          {"scene" => 2, "description" => "Cave with bats"}
        ]
      }
    }.to_yaml)

    File.write(File.join(proj_dir, ".state.yaml"), {
      "project_title" => "Dragon Adventure",
      "status" => "done",
      "scenes" => [
        {"scene" => 1, "description" => "Sunny castle", "status" => "verified"},
        {"scene" => 2, "description" => "Cave with bats", "status" => "done"}
      ],
      "montage" => {"status" => "done"}
    }.to_yaml)
  end

  after do
    FileUtils.rm_rf(tmp_out)
  end

  it "returns health and project list" do
    get "/api/health"
    expect(last_response.status).to eq(200)
    expect(JSON.parse(last_response.body)["version"]).to eq(Arneis::VERSION)

    get "/api/projects"
    expect(last_response.status).to eq(200)
    data = JSON.parse(last_response.body)
    expect(data["projects"].size).to eq(1)
    expect(data["projects"].first["title"]).to eq("Dragon Adventure")
    expect(data["projects"].first["total_cost_usd"]).to eq(4.0)
  end

  it "returns full project details and serves media securely" do
    get "/api/projects/#{proj_id}"
    expect(last_response.status).to eq(200)
    proj = JSON.parse(last_response.body)
    expect(proj["assets"].size).to eq(2)
    expect(proj["assets"].first["eval_score"]).to eq(9)

    get "/media/#{proj_id}/video/scene_1/video.mp4"
    expect(last_response.status).to eq(200)
    expect(last_response.body).to eq("VIDEO_BYTES_1")

    get "/media/#{proj_id}/../../etc/passwd"
    expect(last_response.status).to eq(404)
  end

  it "persists approved, locked, and poster_time_sec (t_n) on assets" do
    post "/api/projects/#{proj_id}/assets/scene_2/state",
      JSON.generate({approved: true, locked: true, poster_time_sec: 4.25}),
      {"CONTENT_TYPE" => "application/json"}
    expect(last_response.status).to eq(200)

    get "/api/projects/#{proj_id}"
    scene2 = JSON.parse(last_response.body)["assets"].find { |a| a["id"] == "scene_2" }
    expect(scene2["approved"]).to be(true)
    expect(scene2["locked"]).to be(true)
    expect(scene2["poster_time_sec"]).to eq(4.25)
  end

  it "reorders scenes via drag-and-drop and marks montage as needs_remux" do
    post "/api/projects/#{proj_id}/reorder",
      JSON.generate({ordered_ids: %w[scene_2 scene_1]}),
      {"CONTENT_TYPE" => "application/json"}
    expect(last_response.status).to eq(200)

    get "/api/projects/#{proj_id}"
    proj = JSON.parse(last_response.body)
    expect(proj["assets"].map { |a| a["id"] }).to eq(%w[scene_2 scene_1])
    expect(proj["needs_remux"]).to be(true)
  end

  it "records per-card feedback, archives to .trash, and restores a previous take" do
    post "/api/projects/#{proj_id}/feedback",
      JSON.generate({target_id: "scene_2", prompt: "rifallo senza pipistrelli", auto_resume: false}),
      {"CONTENT_TYPE" => "application/json"}
    expect(last_response.status).to eq(200)

    get "/api/projects/#{proj_id}"
    scene2 = JSON.parse(last_response.body)["assets"].find { |a| a["id"] == "scene_2" }
    expect(scene2["status"]).to eq("pending")
    expect(scene2["feedback_history"].last["text"]).to eq("rifallo senza pipistrelli")
    expect(scene2["trash_takes"].size).to eq(1)

    take_id = scene2["trash_takes"].first["id"]
    post "/api/projects/#{proj_id}/assets/scene_2/restore",
      JSON.generate({take_id: take_id}),
      {"CONTENT_TYPE" => "application/json"}
    expect(last_response.status).to eq(200)
    expect(File.read(File.join(proj_dir, "video", "scene_2", "video.mp4"))).to eq("VIDEO_BYTES_2")
  end

  describe "POST /api/projects/:id/assets/:asset_id/regenerate" do
    it "archives the current take to .trash/ and resets the asset to pending without new feedback" do
      File.write(File.join(proj_dir, "video", "scene_2", "prompt.txt"), "PROMPT_2")
      state_file = File.join(proj_dir, ".state.yaml")
      state = YAML.load_file(state_file)
      state["scenes"][1].merge!("feedback" => "no bats", "feedback_history" => [{"ts" => "t0", "text" => "no bats"}],
        "error" => "boom", "operation_id" => "op-1", "started_at" => "s", "finished_at" => "f")
      File.write(state_file, state.to_yaml)

      post "/api/projects/#{proj_id}/assets/scene_2/regenerate"
      expect(last_response.status).to eq(200)
      body = JSON.parse(last_response.body)
      expect(body["success"]).to be(true)
      expect(body["asset_id"]).to eq("scene_2")
      expect(body["job"]).to be_nil

      trash_dirs = Dir.glob(File.join(proj_dir, ".trash", "*_scene_2"))
      expect(trash_dirs.size).to eq(1)
      expect(File.read(File.join(trash_dirs.first, "video.mp4"))).to eq("VIDEO_BYTES_2")
      expect(File.exist?(File.join(trash_dirs.first, "prompt.txt"))).to be(true)
      expect(File.exist?(File.join(proj_dir, "video", "scene_2", "video.mp4"))).to be(false)

      new_state = YAML.load_file(state_file)
      scene2 = new_state["scenes"][1]
      expect(scene2["status"]).to eq("pending")
      expect(scene2.keys).not_to include("error", "operation_id", "started_at", "finished_at")
      expect(scene2["feedback"]).to eq("no bats")
      expect(scene2["feedback_history"].size).to eq(1)
      expect(new_state["montage"]["status"]).to eq("pending")
      expect(new_state["status"]).to eq("in_progress")
      expect(new_state["scenes"][0]["status"]).to eq("verified")

      get "/api/projects/#{proj_id}"
      asset = JSON.parse(last_response.body)["assets"].find { |a| a["id"] == "scene_2" }
      expect(asset["trash_takes"].size).to eq(1)
    end

    it "returns 409 for a locked asset and leaves files untouched" do
      post "/api/projects/#{proj_id}/assets/scene_2/state",
        JSON.generate({locked: true}), {"CONTENT_TYPE" => "application/json"}

      post "/api/projects/#{proj_id}/assets/scene_2/regenerate"
      expect(last_response.status).to eq(409)
      body = JSON.parse(last_response.body)
      expect(body["success"]).to be(false)
      expect(body["status"]).to eq("locked")
      expect(File.read(File.join(proj_dir, "video", "scene_2", "video.mp4"))).to eq("VIDEO_BYTES_2")
      expect(Dir.exist?(File.join(proj_dir, ".trash"))).to be(false)
      expect(YAML.load_file(File.join(proj_dir, ".state.yaml"))["scenes"][1]["status"]).to eq("done")
    end

    it "returns 404 for an unknown asset or project" do
      post "/api/projects/#{proj_id}/assets/scene_99/regenerate"
      expect(last_response.status).to eq(404)
      expect(JSON.parse(last_response.body)["success"]).to be(false)

      post "/api/projects/nope_project/assets/scene_1/regenerate"
      expect(last_response.status).to eq(404)
    end
  end

  it "transcribes uploaded voice audio via Gemini" do
    gemini_double = instance_double(Arneis::Generator::Gemini)
    allow(Arneis::Generator::Gemini).to receive(:new).and_return(gemini_double)
    allow(gemini_double).to receive(:generate).and_return({content: "video 2 rifallo senza pipistrelli"})

    tmp_audio = Tempfile.new(["voice", ".webm"])
    tmp_audio.write("WEBM_AUDIO_DATA")
    tmp_audio.rewind

    post "/api/transcribe", audio: Rack::Test::UploadedFile.new(tmp_audio.path, "audio/webm")
    expect(last_response.status).to eq(200)
    expect(JSON.parse(last_response.body)["text"]).to eq("video 2 rifallo senza pipistrelli")
  ensure
    tmp_audio&.close!
  end
end
