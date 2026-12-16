require "spec_helper"
require "rack/test"
require "tmpdir"
require "fileutils"
require "json"
require "arneis"
require "arneis/web/server"

# POST /api/drafts/:id/ideas — pitch cards + Jean-Luc pre-scores (generator and critics are fakes: no AI calls).
RSpec.describe Arneis::Web::Server, "ideas API" do
  include Rack::Test::Methods

  let(:tmp_out) { Dir.mktmpdir("arneis_web_ideas") }

  let(:fake_generator) do
    Class.new do
      attr_reader :calls

      def initialize
        @calls = []
        @n = 0
      end

      def generate(**kw)
        @calls << kw
        Array.new(3) do
          @n += 1
          {id: "idea-#{format("%06d", @n)}", title: "Idea #{@n}", logline: "L#{@n}", tone: "Noir",
           beats: [{title: "B", description: "D", line: "x"}]}
        end
      end
    end.new
  end

  let(:fake_critics) do
    Class.new do
      attr_reader :calls

      def initialize
        @calls = []
      end

      def prescore(cards, theme: nil)
        @calls << {cards: cards, theme: theme}
        cards.map { |c| c.merge(jeanluc: {score: 7.0, verdict: "Bof."}) }
      end
    end.new
  end

  let(:fake_imager) do
    Class.new do
      attr_reader :calls

      def initialize
        @calls = []
      end

      def illustrate(cards, dir:, url_prefix:, reference_images: [])
        @calls << {cards: cards, dir: dir, url_prefix: url_prefix, reference_images: reference_images}
        FileUtils.mkdir_p(dir)
        cards.each_with_index.map do |c, i|
          File.binwrite(File.join(dir, "pitch_#{@calls.size}#{i}.png"), "PNG#{i}")
          c.merge(image_url: "#{url_prefix}/pitch_#{@calls.size}#{i}.png")
        end
      end
    end.new
  end

  def app
    Arneis::Web::Server
  end

  before do
    Arneis::Web::Server.set(:out_dir, tmp_out)
    Arneis::Web::Server.reset_state!
    Arneis::Web::Server.pitch_generator_factory = ->(_model) { fake_generator }
    Arneis::Web::Server.critics_factory = -> { fake_critics }
    Arneis::Web::Server.pitch_imager_factory = ->(_model) { fake_imager }
  end

  after do
    Arneis::Web::Server.pitch_generator_factory = nil
    Arneis::Web::Server.critics_factory = nil
    Arneis::Web::Server.pitch_imager_factory = nil
    FileUtils.rm_rf(tmp_out)
  end

  def json
    JSON.parse(last_response.body)
  end

  def new_draft(attrs)
    post "/api/drafts", JSON.generate(attrs)
    json["draft"]["id"]
  end

  it "generates scored pitch cards and stores them in the draft" do
    id = new_draft("theme" => "Compleanno di papà", "tone" => ["Noir"], "languages" => %w[it en], "scenes" => 3, "cast" => ["yukihiro"])
    post "/api/drafts/#{id}/ideas"
    expect(last_response.status).to eq(200)
    ideas = json["ideas"]
    expect(ideas.size).to eq(3)
    expect(ideas.first["jeanluc"]).to eq("score" => 7.0, "verdict" => "Bof.")

    call = fake_generator.calls.last
    expect(call).to include(theme: "Compleanno di papà", tone: ["Noir"], languages: %w[it en], scenes: 3)
    expect(call[:cast].first).to include(id: "yukihiro", name: "Yukihiro")
    expect(call[:cast].first.keys).not_to include(:thumb_url, :yaml_path)
    expect(fake_critics.calls.last[:theme]).to eq("Compleanno di papà")

    get "/api/drafts/#{id}"
    expect(json["draft"]["ideas"].map { |i| i["title"] }).to eq(["Idea 1", "Idea 2", "Idea 3"])
  end

  it "skips Jean-Luc when the plot critic is disabled" do
    id = new_draft("theme" => "Natale", "critics" => {"plot" => {"enabled" => false}})
    post "/api/drafts/#{id}/ideas"
    expect(last_response.status).to eq(200)
    expect(fake_critics.calls).to be_empty
    expect(json["ideas"].first).not_to have_key("jeanluc")
  end

  it "regenerates: replaces cards, keeps the picked card first and avoids old titles" do
    id = new_draft("theme" => "Natale")
    post "/api/drafts/#{id}/ideas"
    picked = json["ideas"][1]
    patch "/api/drafts/#{id}", JSON.generate({picked_idea: picked})
    expect(last_response.status).to eq(200)

    post "/api/drafts/#{id}/ideas"
    ideas = json["ideas"]
    expect(ideas.first["id"]).to eq(picked["id"])
    expect(ideas.map { |i| i["title"] }).to eq(["Idea 2", "Idea 4", "Idea 5", "Idea 6"])
    expect(fake_generator.calls.last[:avoid_titles]).to include("Idea 1", "Idea 2", "Idea 3")
    expect(fake_critics.calls.last[:cards].map { |c| c[:title] }).to eq(["Idea 4", "Idea 5", "Idea 6"])
  end

  it "requires a theme, 404s unknown drafts and maps generator errors to 502" do
    id = new_draft("title" => "no theme")
    post "/api/drafts/#{id}/ideas"
    expect(last_response.status).to eq(400)

    post "/api/drafts/doesnotexist/ideas"
    expect(last_response.status).to eq(404)

    id2 = new_draft("theme" => "x")
    allow(fake_generator).to receive(:generate).and_raise(Arneis::PitchGenerator::Error, "Gemini did not return valid JSON")
    post "/api/drafts/#{id2}/ideas"
    expect(last_response.status).to eq(502)
    expect(json["error"]).to include("valid JSON")
  end

  it "accepts an optional count (3-5)" do
    id = new_draft("theme" => "x")
    post "/api/drafts/#{id}/ideas", JSON.generate({count: 5})
    expect(fake_generator.calls.last[:count]).to eq(5)
  end

  describe "pitch card images" do
    let(:local) { {"HTTP_HOST" => "localhost:4567", "REMOTE_ADDR" => "127.0.0.1"} }

    it "illustrates new cards with cast photos as references and stores image_url (no paths leaked)" do
      id = new_draft("theme" => "Natale", "cast" => ["yukihiro"])
      post "/api/drafts/#{id}/ideas"
      expect(last_response.status).to eq(200)
      expect(json["ideas"].first["image_url"]).to eq("/drafts/#{id}/pitch/pitch_10.png")
      call = fake_imager.calls.last
      expect(call[:dir]).to eq(File.join(tmp_out, ".drafts", id))
      expect(call[:reference_images]).not_to be_empty
      expect(call[:reference_images].all? { |r| r.include?("yukihiro") }).to be true
      expect(last_response.body).not_to include("data/characters")
    end

    it "skips images when images: false is posted" do
      id = new_draft("theme" => "Natale")
      post "/api/drafts/#{id}/ideas", JSON.generate({images: false})
      expect(fake_imager.calls).to be_empty
      expect(json["ideas"].first).not_to have_key("image_url")
    end

    it "serves cached pitch images through a safe route" do
      id = new_draft("theme" => "Natale")
      post "/api/drafts/#{id}/ideas"
      get "/drafts/#{id}/pitch/pitch_10.png"
      expect(last_response.status).to eq(200)
      expect(last_response.body).to eq("PNG0")

      get "/drafts/#{id}/pitch/..%2F#{id}.yaml"
      expect(last_response.status).to eq(404)
      get "/drafts/#{id}/pitch/evil.sh"
      expect(last_response.status).to eq(404)
      get "/drafts/..%2F..%2Fetc/pitch/pitch_1.png"
      expect(last_response.status).to eq(404)
    end

    it "serves pitch images of drafts with a private cast only to localhost" do
      priv = Dir.mktmpdir("arneis_priv_pitch")
      FileUtils.mkdir_p(File.join(priv, "secretkid"))
      File.write(File.join(priv, "secretkid", "character.yaml"), {"name" => "Secret Kid", "consistency_images" => "."}.to_yaml)
      old = ENV[Arneis::Character::PRIVATE_DIR_ENV]
      ENV[Arneis::Character::PRIVATE_DIR_ENV] = priv
      Arneis::Web::Server.reset_state!
      Arneis::Web::Server.pitch_generator_factory = ->(_model) { fake_generator }
      Arneis::Web::Server.critics_factory = -> { fake_critics }
      Arneis::Web::Server.pitch_imager_factory = ->(_model) { fake_imager }

      post "/api/drafts", JSON.generate({theme: "x", cast: ["secretkid"]}), local
      id = json["draft"]["id"]
      post "/api/drafts/#{id}/ideas", nil, local
      get "/drafts/#{id}/pitch/pitch_10.png", {}, local
      expect(last_response.status).to eq(200)
      get "/drafts/#{id}/pitch/pitch_10.png", {}, {"HTTP_HOST" => "example.org", "REMOTE_ADDR" => "10.1.2.3"}
      expect(last_response.status).to eq(403)
    ensure
      ENV[Arneis::Character::PRIVATE_DIR_ENV] = old
      FileUtils.rm_rf(priv) if priv
    end
  end
end
