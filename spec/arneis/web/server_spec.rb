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

  describe "model selector" do
    it "GET /api/models returns the catalog with kinds incl. the video default" do
      get "/api/models"
      expect(last_response.status).to eq(200)
      data = JSON.parse(last_response.body)
      expect(data["kinds"].keys).to include("text", "video", "image", "music")
      expect(data["kinds"]["video"]["default"]).to eq(Arneis::ModelCatalog.default_id("video"))
      expect(data["kinds"]["video"]["models"].map { |m| m["id"] }).to include("veo-3.1-generate-001")
      expect(data).to include("stale", "age_days", "updated_at")
    end

    it "exposes effective models (catalog defaults) on GET project" do
      get "/api/projects/#{proj_id}"
      proj = JSON.parse(last_response.body)
      expect(proj["models"]["video"]).to eq(Arneis::ModelCatalog.default_id("video"))
      expect(proj).to have_key("models_catalog_stale")
    end

    it "persists a valid model in .state.yaml and returns it on GET project" do
      post "/api/projects/#{proj_id}/models", JSON.generate({video: "veo-3.1-generate-001"}), {"CONTENT_TYPE" => "application/json"}
      expect(last_response.status).to eq(200)
      body = JSON.parse(last_response.body)
      expect(body["success"]).to be(true)
      expect(body["models"]["video"]).to eq("veo-3.1-generate-001")
      expect(YAML.load_file(File.join(proj_dir, ".state.yaml"))["models"]).to eq({"video" => "veo-3.1-generate-001"})

      get "/api/projects/#{proj_id}"
      expect(JSON.parse(last_response.body)["models"]["video"]).to eq("veo-3.1-generate-001")
    end

    it "rejects an unknown model id with 400" do
      post "/api/projects/#{proj_id}/models", JSON.generate({video: "veo-9000"}), {"CONTENT_TYPE" => "application/json"}
      expect(last_response.status).to eq(400)
      expect(JSON.parse(last_response.body)["error"]).to include("veo-9000")
    end

    it "rejects an unknown kind with 400 and an unknown project with 404" do
      post "/api/projects/#{proj_id}/models", JSON.generate({hologram: "x"}), {"CONTENT_TYPE" => "application/json"}
      expect(last_response.status).to eq(400)

      post "/api/projects/nope_project/models", JSON.generate({video: "veo-3.1-generate-001"}), {"CONTENT_TYPE" => "application/json"}
      expect(last_response.status).to eq(404)
    end

    it "rejects an unsupported (not wired yet) model with 400" do
      post "/api/projects/#{proj_id}/models", JSON.generate({video: "gemini-omni-1.2-flash"}), {"CONTENT_TYPE" => "application/json"}
      expect(last_response.status).to eq(400)
      expect(JSON.parse(last_response.body)["error"]).to include("not wired yet")
      expect(YAML.load_file(File.join(proj_dir, ".state.yaml"))).not_to have_key("models")
    end
  end

  describe "card titles" do
    it "uses an explicit scene title, else derives a short title from the description" do
      state_file = File.join(proj_dir, ".state.yaml")
      state = YAML.load_file(state_file)
      state["scenes"][0]["title"] = "The Castle"
      state["scenes"][1]["description"] = "8-second cheesy 90s shot of a dark cave full of screeching bats flying around the dragon. Then more."
      File.write(state_file, state.to_yaml)

      get "/api/projects/#{proj_id}"
      assets = JSON.parse(last_response.body)["assets"]
      expect(assets[0]["label"]).to eq("The Castle")
      expect(assets[0]["position"]).to eq(1)
      derived = assets[1]["label"]
      expect(derived).not_to match(/\AScene \d+\z/)
      expect(derived).to start_with("A dark cave").or start_with("Dark cave")
      expect(derived.length).to be <= 49
    end
  end

  describe "caching and SSE dedup" do
    it "serves studio.html with no-store and versioned asset URLs" do
      get "/studio.html"
      expect(last_response.status).to eq(200)
      expect(last_response.headers["Cache-Control"]).to include("no-store")
      expect(last_response.body).to match(%r{/studio\.js\?v=[^"]+"})
      expect(last_response.body).to match(%r{/studio\.css\?v=[^"]+"})
    end

    it "serves static studio.js with no-store" do
      get "/studio.js"
      expect(last_response.status).to eq(200)
      expect(last_response.headers["Cache-Control"]).to include("no-store")
    end

    it "computes a state signature that ignores mtime and job logs" do
      a = {id: "x", updated_at: "t1", job: {running: true, logs: ["a"]}}
      b = {id: "x", updated_at: "t2", job: {running: true, logs: ["a", "b"]}}
      expect(described_class.state_signature(a)).to eq(described_class.state_signature(b))
      expect(described_class.state_signature(a)).not_to eq(described_class.state_signature(a.merge(id: "y")))
    end
  end

  describe "characters (cast)" do
    it "lists characters with thumb urls and serves only consistency images" do
      get "/api/characters"
      expect(last_response.status).to eq(200)
      chars = JSON.parse(last_response.body)["characters"]
      aline = chars.find { |c| c["id"] == "aline" }
      expect(aline).to include("name" => "Aline", "thumb_url" => "/characters/aline/thumb")

      get "/characters/aline/thumb"
      expect(last_response.status).to eq(200)
      expect(Arneis::Character.find("aline").consistency_images.map { |f| File.binread(f) }).to include(last_response.body)

      get "/characters/nope/thumb"
      expect(last_response.status).to eq(404)
      get "/characters/..%2F..%2Fetc%2Fpasswd/thumb"
      expect(last_response.status).to eq(404)
      get "/characters/../../etc/passwd"
      expect(last_response.status).to eq(404)
    end

    it "persists a validated cast and exposes it on GET project" do
      post "/api/projects/#{proj_id}/characters", JSON.generate({characters: %w[aline]}), {"CONTENT_TYPE" => "application/json"}
      expect(last_response.status).to eq(200)
      expect(YAML.load_file(File.join(proj_dir, ".state.yaml"))["characters"]).to eq(%w[aline])

      get "/api/projects/#{proj_id}"
      expect(JSON.parse(last_response.body)["characters"]).to eq(%w[aline])

      post "/api/projects/#{proj_id}/characters", JSON.generate({characters: []}), {"CONTENT_TYPE" => "application/json"}
      expect(last_response.status).to eq(200)
      expect(YAML.load_file(File.join(proj_dir, ".state.yaml"))["characters"]).to eq([])
    end

    it "rejects unknown characters, bad shapes and unknown projects" do
      post "/api/projects/#{proj_id}/characters", JSON.generate({characters: %w[aline darth_vader]}), {"CONTENT_TYPE" => "application/json"}
      expect(last_response.status).to eq(400)
      expect(JSON.parse(last_response.body)["error"]).to include("darth_vader")

      post "/api/projects/#{proj_id}/characters", JSON.generate({characters: "aline"}), {"CONTENT_TYPE" => "application/json"}
      expect(last_response.status).to eq(400)
      expect(YAML.load_file(File.join(proj_dir, ".state.yaml"))).not_to have_key("characters")

      post "/api/projects/nope_project/characters", JSON.generate({characters: []}), {"CONTENT_TYPE" => "application/json"}
      expect(last_response.status).to eq(404)
    end
  end

  describe "timeline trim" do
    def trim(asset_id, body)
      post "/api/projects/#{proj_id}/assets/#{asset_id}/trim", JSON.generate(body), {"CONTENT_TYPE" => "application/json"}
    end

    it "persists rounded in/out, marks montage pending and exposes them on GET project" do
      trim("scene_2", {in_sec: 1.234, out_sec: 7.5})
      expect(last_response.status).to eq(200)
      scene2 = YAML.load_file(File.join(proj_dir, ".state.yaml"))["scenes"][1]
      expect(scene2).to include("in_sec" => 1.23, "out_sec" => 7.5)
      expect(YAML.load_file(File.join(proj_dir, ".state.yaml"))["montage"]["status"]).to eq("pending")

      get "/api/projects/#{proj_id}"
      proj = JSON.parse(last_response.body)
      asset = proj["assets"].find { |a| a["id"] == "scene_2" }
      expect(asset).to include("in_sec" => 1.23, "out_sec" => 7.5, "characters" => [])
      expect(asset).to have_key("media_duration_sec")
      expect(proj["montage_status"]).to eq("pending")
      expect(proj["needs_remux"]).to be(true)

      trim("scene_2", {out_sec: nil})
      expect(last_response.status).to eq(200)
      expect(YAML.load_file(File.join(proj_dir, ".state.yaml"))["scenes"][1]).not_to have_key("out_sec")
    end

    it "rejects in >= out, negative values, non-numbers and unknown assets" do
      trim("scene_1", {in_sec: 5, out_sec: 5})
      expect(last_response.status).to eq(400)
      trim("scene_1", {in_sec: 6, out_sec: 2})
      expect(last_response.status).to eq(400)
      trim("scene_1", {in_sec: -1})
      expect(last_response.status).to eq(400)
      trim("scene_1", {in_sec: "abc"})
      expect(last_response.status).to eq(400)
      expect(YAML.load_file(File.join(proj_dir, ".state.yaml"))["scenes"][0]).not_to have_key("in_sec")

      trim("scene_99", {in_sec: 1})
      expect(last_response.status).to eq(404)
      post "/api/projects/nope_project/assets/scene_1/trim", JSON.generate({in_sec: 1}), {"CONTENT_TYPE" => "application/json"}
      expect(last_response.status).to eq(404)
    end
  end

  describe "final montage exposure" do
    it "exposes final_video_url, keyframe_url, and scene characters" do
      File.write(File.join(proj_dir, "final_video.mp4"), "FINAL")
      File.write(File.join(proj_dir, "video", "scene_1", "keyframe.png"), "PNG")
      state_file = File.join(proj_dir, ".state.yaml")
      state = YAML.load_file(state_file)
      state["scenes"][0].merge!("keyframe" => "video/scene_1/keyframe.png", "characters" => ["riccardo"], "keyframe_model" => "nb3")
      state["characters"] = ["riccardo"]
      File.write(state_file, state.to_yaml)

      get "/api/projects/#{proj_id}"
      proj = JSON.parse(last_response.body)
      expect(proj["final_video_url"]).to match(%r{\A/media/#{proj_id}/final_video\.mp4\?v=\d+\z})
      expect(proj["characters"]).to eq(["riccardo"])
      expect(proj["montage_status"]).to eq("done")
      scene1 = proj["assets"].first
      expect(scene1["keyframe_url"]).to start_with("/media/#{proj_id}/video/scene_1/keyframe.png?v=")
      expect(scene1["characters"]).to eq(["riccardo"])
      expect(scene1["keyframe_model"]).to eq("nb3")
      expect(scene1["in_sec"]).to eq(0.0)
      expect(scene1["out_sec"]).to be_nil
    end

    it "keeps POST /remux available" do
      post "/api/projects/#{proj_id}/remux"
      expect(last_response.status).to eq(200)
      expect(JSON.parse(last_response.body)["started"]).to be(true)
    end
  end

  it "exposes error_hint on failed assets" do
    state_file = File.join(proj_dir, ".state.yaml")
    state = YAML.load_file(state_file)
    state["scenes"][1].merge!("status" => "failed", "error" => "blocked by third-party content providers", "error_hint" => "Remove names of copyrighted characters")
    File.write(state_file, state.to_yaml)

    get "/api/projects/#{proj_id}"
    scene2 = JSON.parse(last_response.body)["assets"].find { |a| a["id"] == "scene_2" }
    expect(scene2["error_hint"]).to eq("Remove names of copyrighted characters")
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
