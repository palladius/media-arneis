require "spec_helper"
require "rack/test"
require "tmpdir"
require "fileutils"
require "yaml"
require "json"
require "arneis"
require "arneis/web/server"

# Draft rows on the Synoptic must open the wizard (new.html), never studio.html (which 404s for drafts).
RSpec.describe Arneis::Web::Server, "draft links" do
  include Rack::Test::Methods

  let(:tmp_out) { Dir.mktmpdir("arneis_web_draft_links") }
  let(:proj_id) { "20261201_120000_dragon" }

  def app
    Arneis::Web::Server
  end

  before do
    Arneis::Web::Server.set(:out_dir, tmp_out)
    Arneis::Web::Server.reset_state!
    dir = File.join(tmp_out, proj_id)
    FileUtils.mkdir_p(dir)
    File.write(File.join(dir, ".state.yaml"), {"project_title" => "Dragon", "status" => "done", "scenes" => []}.to_yaml)
  end

  after { FileUtils.rm_rf(tmp_out) }

  def create_draft(attrs = {"title" => "Compleanno di papà", "theme" => "50 anni <script>alert(1)</script>"})
    post "/api/drafts", JSON.generate(attrs)
    JSON.parse(last_response.body)["draft"]["id"]
  end

  it "gives drafts a new.html href and projects a studio.html href" do
    draft_id = create_draft
    get "/api/projects"
    projects = JSON.parse(last_response.body)["projects"]
    draft = projects.find { |p| p["id"] == draft_id }
    proj = projects.find { |p| p["id"] == proj_id }
    expect(draft["href"]).to eq("new.html?draft=#{draft_id}")
    expect(proj["href"]).to eq("studio.html?project=#{proj_id}")
  end

  it "returns 404 with a draft hint when a draft id is opened as a project" do
    draft_id = create_draft
    get "/api/projects/#{draft_id}"
    expect(last_response.status).to eq(404)
    body = JSON.parse(last_response.body)
    expect(body).to include("draft" => true, "href" => "new.html?draft=#{draft_id}")

    get "/api/projects/nope_nope"
    expect(last_response.status).to eq(404)
    expect(JSON.parse(last_response.body)).not_to have_key("draft")
  end

  it "serves a no-store new.html placeholder showing the draft read-only (escaped)" do
    draft_id = create_draft
    get "/new.html", draft: draft_id
    expect(last_response.status).to eq(200)
    expect(last_response.headers["Content-Type"]).to include("text/html")
    expect(last_response.headers["Cache-Control"]).to include("no-store")
    html = last_response.body
    expect(html).to include("Compleanno di papà", "carlessian-header", "carlessian-footer", "coming soon", "/synoptic.html")
    expect(html).not_to include("<script>alert(1)</script>")
    expect(html).to include("&lt;script&gt;")
  end

  it "serves new.html without a draft and with an unknown draft (no crash)" do
    get "/new.html"
    expect(last_response.status).to eq(200)
    get "/new.html", draft: "../../etc/passwd"
    expect(last_response.status).to eq(200)
    expect(last_response.body).to include("Draft not found")
  end
end
