require "spec_helper"
require "rack/test"
require "tmpdir"
require "fileutils"
require "yaml"
require "json"
require "arneis"
require "arneis/web/server"

# GET /api/characters?include_private=1 and the localhost-only thumb route for private characters.
RSpec.describe Arneis::Web::Server, "private characters API" do
  include Rack::Test::Methods

  let(:tmp_out) { Dir.mktmpdir("arneis_web_chars_out") }
  let(:priv_dir) { Dir.mktmpdir("arneis_web_private_chars") }

  def app
    Arneis::Web::Server
  end

  around do |ex|
    old = ENV[Arneis::Character::PRIVATE_DIR_ENV]
    ENV[Arneis::Character::PRIVATE_DIR_ENV] = priv_dir
    ex.run
  ensure
    ENV[Arneis::Character::PRIVATE_DIR_ENV] = old
  end

  before do
    FileUtils.mkdir_p(File.join(priv_dir, "secretkid"))
    File.write(File.join(priv_dir, "secretkid", "character.yaml"),
      {"name" => "Secret Kid", "emoji" => "👦", "visual_look" => "short brown hair", "consistency_images" => "."}.to_yaml)
    File.write(File.join(priv_dir, "secretkid", "photo.jpg"), "PRIVATE_JPEG")
    Arneis::Web::Server.set(:out_dir, tmp_out)
    Arneis::Web::Server.reset_state!
  end

  after do
    FileUtils.rm_rf(tmp_out)
    FileUtils.rm_rf(priv_dir)
  end

  let(:local) { {"HTTP_HOST" => "localhost:4567", "REMOTE_ADDR" => "127.0.0.1"} }

  def characters_payload(env = local, query = "?include_private=1")
    get "/api/characters#{query}", {}, env
    expect(last_response.status).to eq(200)
    JSON.parse(last_response.body)["characters"]
  end

  it "hides private characters unless include_private=1" do
    ids = characters_payload(local, "").map { |c| c["id"] }
    expect(ids).to include("yukihiro")
    expect(ids).not_to include("secretkid")
  end

  it "returns private: true entries with include_private=1 on localhost" do
    chars = characters_payload
    kid = chars.find { |c| c["id"] == "secretkid" }
    expect(kid).to include("private" => true, "name" => "Secret Kid", "thumb_url" => "/characters/secretkid/thumb")
    expect(kid["visual_look"]).to eq("short brown hair")
    expect(chars.find { |c| c["id"] == "yukihiro" }["private"]).to be false
  end

  it "never leaks filesystem paths in the payload" do
    body = characters_payload.to_json
    expect(body).not_to include(priv_dir)
    expect(body).not_to include("photo.jpg")
    expect(body).not_to include(".git-privatize")
  end

  it "does not list private characters for non-local requests" do
    ids = characters_payload({"HTTP_HOST" => "example.org", "REMOTE_ADDR" => "10.1.2.3"}).map { |c| c["id"] }
    expect(ids).not_to include("secretkid")
  end

  it "serves private thumbs only to localhost hosts" do
    get "/characters/secretkid/thumb", {}, local
    expect(last_response.status).to eq(200)
    expect(last_response.body).to eq("PRIVATE_JPEG")
    expect(last_response.headers["Cache-Control"]).to include("private")

    get "/characters/secretkid/thumb", {}, {"HTTP_HOST" => "example.org", "REMOTE_ADDR" => "127.0.0.1"}
    expect(last_response.status).to eq(403)

    get "/characters/secretkid/thumb", {}, {"HTTP_HOST" => "localhost", "REMOTE_ADDR" => "10.1.2.3"}
    expect(last_response.status).to eq(403)
  end

  it "still serves public thumbs to any permitted host" do
    get "/characters/yukihiro/thumb", {}, {"HTTP_HOST" => "example.org"}
    expect(last_response.status).to eq(200)
  end

  it "accepts private ids when setting project characters from localhost" do
    proj = File.join(tmp_out, "20261216_000000_kid")
    FileUtils.mkdir_p(proj)
    File.write(File.join(proj, ".state.yaml"), {"project_title" => "Kid", "scenes" => []}.to_yaml)

    post "/api/projects/20261216_000000_kid/characters", JSON.generate({characters: %w[secretkid yukihiro]}), local
    expect(last_response.status).to eq(200)
    expect(YAML.load_file(File.join(proj, ".state.yaml"))["characters"]).to eq(%w[secretkid yukihiro])

    post "/api/projects/20261216_000000_kid/characters", JSON.generate({characters: %w[secretkid]}),
      {"HTTP_HOST" => "example.org", "REMOTE_ADDR" => "10.1.2.3"}
    expect(last_response.status).to eq(400)
  end
end
