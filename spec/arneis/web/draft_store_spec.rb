require "spec_helper"
require "rack/test"
require "tmpdir"
require "fileutils"
require "yaml"
require "json"
require "arneis"
require "arneis/web/server"
require "arneis/web/draft_store"

RSpec.describe Arneis::Web::DraftStore do
  let(:tmp_out) { Dir.mktmpdir("arneis_drafts") }
  let(:store) { described_class.new(tmp_out) }

  after { FileUtils.rm_rf(tmp_out) }

  it "creates a draft with wizard defaults under out/.drafts/<id>.yaml" do
    draft = store.create
    expect(draft["id"]).to match(described_class::ID_RE)
    path = File.join(tmp_out, ".drafts", "#{draft["id"]}.yaml")
    expect(File).to exist(path)
    expect(draft).to include(
      "kind" => "VideoProject", "status" => "draft", "scenes" => 4, "languages" => ["it"],
      "tone" => [], "cast" => [], "budget" => {"max_rounds_per_scene" => 10}
    )
    expect(draft["critics"]).to eq(
      "plot" => {"enabled" => true, "threshold" => 9},
      "likeness" => {"enabled" => true, "threshold" => 8.5},
      "graphics" => {"enabled" => false, "threshold" => 8}
    )
    expect(draft["models"]["video"]).to eq(Arneis::ModelCatalog.default_id("video"))
    expect(draft["models"]["text"]).to eq(Arneis::ModelCatalog.default_id("text"))
    expect(YAML.safe_load_file(path)["id"]).to eq(draft["id"])
  end

  it "accepts initial attributes on create (validated)" do
    draft = store.create("theme" => "Compleanno di papà", "scenes" => 6)
    expect(draft).to include("theme" => "Compleanno di papà", "scenes" => 6)
  end

  it "deep-merges patches and bumps updated_at" do
    draft = store.create
    res = store.update(draft["id"], {"critics" => {"plot" => {"threshold" => 9.5}}, "cast" => ["yukihiro"], "step" => 2})
    expect(res[:success]).to be true
    reloaded = store.get(draft["id"])
    expect(reloaded["critics"]["plot"]).to eq("enabled" => true, "threshold" => 9.5)
    expect(reloaded["critics"]["likeness"]["threshold"]).to eq(8.5)
    expect(reloaded["cast"]).to eq(["yukihiro"])
    expect(reloaded["step"]).to eq(2)
  end

  it "replaces arrays instead of merging them" do
    draft = store.create("languages" => %w[it en])
    store.update(draft["id"], {"languages" => ["en"]})
    expect(store.get(draft["id"])["languages"]).to eq(["en"])
  end

  it "rejects unknown keys and invalid values" do
    id = store.create["id"]
    expect(store.update(id, {"evil" => 1})).to include(success: false, status: "invalid")
    expect(store.update(id, {"scenes" => 42})).to include(success: false, status: "invalid")
    expect(store.update(id, {"languages" => ["klingon"]})).to include(success: false, status: "invalid")
    expect(store.update(id, {"critics" => {"plot" => {"threshold" => 11}}})).to include(success: false, status: "invalid")
    expect(store.update(id, {"critics" => {"sauron" => {"enabled" => true}}})).to include(success: false, status: "invalid")
    expect(store.update(id, {"budget" => {"max_rounds_per_scene" => 0}})).to include(success: false, status: "invalid")
    expect(store.update(id, {"models" => {"video" => "not-a-model"}})).to include(success: false, status: "invalid")
    expect(store.update(id, {"cast" => ["../etc/passwd"]})).to include(success: false, status: "invalid")
    expect(store.update(id, {"id" => "hijack"})).to include(success: false, status: "invalid")
  end

  it "rejects traversal and malformed ids" do
    ["../evil1", "abc", "UPPER_case", "a/b/cdefg", "..%2f..", "x" * 65, nil, ""].each do |bad|
      expect(store.get(bad)).to be_nil
      expect(store.update(bad, {"scenes" => 3})).to include(success: false, status: "not_found")
    end
  end

  it "lists drafts as kind Draft summaries" do
    store.create("title" => "Mission Torta")
    list = store.list
    expect(list.size).to eq(1)
    expect(list.first).to include(kind: "Draft", status: "draft", title: "Mission Torta", target_kind: "VideoProject")
  end
end

RSpec.describe Arneis::Web::Server, "drafts API" do
  include Rack::Test::Methods

  let(:tmp_out) { Dir.mktmpdir("arneis_web_drafts") }

  def app
    Arneis::Web::Server
  end

  before do
    Arneis::Web::Server.set(:out_dir, tmp_out)
    Arneis::Web::Server.reset_state!
  end

  after { FileUtils.rm_rf(tmp_out) }

  def json
    JSON.parse(last_response.body)
  end

  it "POST /api/drafts creates, GET returns, PATCH updates" do
    post "/api/drafts", JSON.generate({theme: "Natale"})
    expect(last_response.status).to eq(201)
    id = json["draft"]["id"]
    expect(json["draft"]["theme"]).to eq("Natale")
    expect(File).to exist(File.join(tmp_out, ".drafts", "#{id}.yaml"))

    get "/api/drafts/#{id}"
    expect(last_response.status).to eq(200)
    expect(json["draft"]["scenes"]).to eq(4)

    patch "/api/drafts/#{id}", JSON.generate({scenes: 5, critics: {graphics: {enabled: true}}})
    expect(last_response.status).to eq(200)
    expect(json["draft"]["scenes"]).to eq(5)
    expect(json["draft"]["critics"]["graphics"]).to eq("enabled" => true, "threshold" => 8)
  end

  it "returns 400 on invalid patches and 404 on unknown or malicious ids" do
    post "/api/drafts"
    id = json["draft"]["id"]
    patch "/api/drafts/#{id}", JSON.generate({nope: true})
    expect(last_response.status).to eq(400)

    get "/api/drafts/doesnotexist"
    expect(last_response.status).to eq(404)
    get "/api/drafts/..%2F..%2Fetc%2Fpasswd"
    expect(last_response.status).to eq(404)
    patch "/api/drafts/..%2Fevil1", JSON.generate({scenes: 3})
    expect(last_response.status).to eq(404)
  end

  it "rejects unknown cast ids against the character catalog" do
    post "/api/drafts"
    id = json["draft"]["id"]
    patch "/api/drafts/#{id}", JSON.generate({cast: ["nobody_here"]})
    expect(last_response.status).to eq(400)
    patch "/api/drafts/#{id}", JSON.generate({cast: ["yukihiro"]})
    expect(last_response.status).to eq(200)
  end

  it "lists drafts in GET /api/projects as kind Draft" do
    post "/api/drafts", JSON.generate({title: "Bozza"})
    get "/api/projects"
    drafts = json["projects"].select { |p| p["kind"] == "Draft" }
    expect(drafts.size).to eq(1)
    expect(drafts.first).to include("status" => "draft", "title" => "Bozza")
  end
end
