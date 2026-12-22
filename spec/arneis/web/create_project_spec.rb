require "spec_helper"
require "rack/test"
require "tmpdir"
require "fileutils"
require "yaml"
require "json"
require "arneis"
require "arneis/web/server"

# POST /api/drafts/:id/create {generate, critics}: draft -> out/<ts>_<slug>/ (JobRunner mocked: no arnectl, no AI).
RSpec.describe Arneis::Web::Server, "create project from draft" do
  include Rack::Test::Methods

  let(:tmp_out) { Dir.mktmpdir("arneis_web_create") }
  let(:runner) { Arneis::Web::Server.job_runner }

  def app
    Arneis::Web::Server
  end

  before do
    Arneis::Web::Server.set(:out_dir, tmp_out)
    Arneis::Web::Server.reset_state!
    allow(runner).to receive(:spawn_arnectl).and_return({started: true, command: "arnectl (mocked)"})
  end

  after { FileUtils.rm_rf(tmp_out) }

  def json
    JSON.parse(last_response.body)
  end

  def ready_draft(extra = {})
    post "/api/drafts", JSON.generate({theme: "Compleanno di papà", scenes: 2, cast: ["yukihiro"],
                                       budget: {max_rounds_per_scene: 3}}.merge(extra))
    id = json["draft"]["id"]
    picked = {id: "idea-aaaaaa", title: "Operazione Torta", logline: "Kids steal the cake", tone: "Action",
              beats: [{title: "Piano", description: "Kids plan the heist", line: "Si parte"},
                {title: "Fuga", description: "Dog chases kids", line: ""}]}
    patch "/api/drafts/#{id}", JSON.generate({picked_idea: picked})
    id
  end

  it "creates out/<ts>_<slug>/ and returns the studio URL without spawning anything by default" do
    id = ready_draft
    post "/api/drafts/#{id}/create"
    expect(last_response.status).to eq(201)
    pid = json["project_id"]
    expect(pid).to match(/\A\d{8}_\d{6}_operazione-torta\z/)
    expect(json["studio_url"]).to eq("studio.html?project=#{pid}")
    expect(json["job"]).to be_nil
    expect(runner).not_to have_received(:spawn_arnectl)

    dir = File.join(tmp_out, pid)
    expect(File).to exist(File.join(dir, "operazione-torta.yaml"))
    state = YAML.load_file(File.join(dir, ".state.yaml"))
    expect(state["characters"]).to eq(["yukihiro"])
    expect(state["budget"]["max_rounds_per_scene"]).to eq(3)

    get "/api/projects/#{pid}"
    expect(last_response.status).to eq(200)
  end

  it "marks the draft as created (and hides it from the drafts list)" do
    id = ready_draft
    post "/api/drafts/#{id}/create"
    pid = json["project_id"]
    get "/api/drafts/#{id}"
    expect(json["draft"]).to include("status" => "created", "project_id" => pid)
    get "/api/projects"
    expect(json["projects"].map { |p| p["id"] }).to include(pid)
    expect(json["projects"].map { |p| p["id"] }).not_to include(id)

    post "/api/drafts/#{id}/create"
    expect(last_response.status).to eq(409)
    expect(json["project_id"]).to eq(pid)
  end

  it "spawns arnectl resume when generate: true" do
    id = ready_draft
    post "/api/drafts/#{id}/create", JSON.generate({generate: true})
    pid = json["project_id"]
    expect(runner).to have_received(:spawn_arnectl).with(pid, "resume", File.join(tmp_out, pid))
    expect(json["job"]).to include("started" => true)
  end

  it "spawns the critic loop with the draft budget when critics: true" do
    id = ready_draft
    post "/api/drafts/#{id}/create", JSON.generate({generate: true, critics: true})
    pid = json["project_id"]
    expect(runner).to have_received(:spawn_arnectl).once
      .with(pid, "critics", File.join(tmp_out, pid), "--max-rounds", "3", "--generate")
  end

  it "422s with errors when the draft cannot become a project, 404 for unknown drafts" do
    post "/api/drafts", JSON.generate({theme: "x"})
    id = json["draft"]["id"]
    post "/api/drafts/#{id}/create"
    expect(last_response.status).to eq(422)
    expect(json["error"]).to match(/storyboard/)
    expect(Dir.children(tmp_out) - [".drafts"]).to be_empty

    post "/api/drafts/nope_nope/create"
    expect(last_response.status).to eq(404)
  end
end
