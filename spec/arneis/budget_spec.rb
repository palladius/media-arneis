require "spec_helper"
require "arneis/budget"

RSpec.describe Arneis::Budget do
  let(:p) { Arneis::Pricing }

  it "estimates $ = scenes x max_rounds x Veo + keyframes + music" do
    est = described_class.estimate(scenes: 4, max_rounds_per_scene: 10, cast: ["riccardo"], music: true)
    expected_video = 4 * 10 * p::COST_PER_VEO_GEN
    expected_keyframes = 4 * 10 * p::COST_PER_IMAGEN_GEN
    expect(est[:video_usd]).to eq(expected_video)
    expect(est[:keyframes_usd]).to eq(expected_keyframes)
    expect(est[:music_usd]).to eq(p::COST_PER_LYRIA_GEN)
    expect(est[:max_total_usd]).to eq((expected_video + expected_keyframes + p::COST_PER_LYRIA_GEN).round(2))
    expect(est[:first_pass_usd]).to eq((4 * p::COST_PER_VEO_GEN + 4 * p::COST_PER_IMAGEN_GEN + p::COST_PER_LYRIA_GEN).round(2))
  end

  it "skips keyframes without a cast and music when not requested" do
    est = described_class.estimate(scenes: 2, max_rounds_per_scene: 3, cast: [], music: false)
    expect(est[:keyframes_usd]).to eq(0.0)
    expect(est[:music_usd]).to eq(0.0)
    expect(est[:max_total_usd]).to eq((2 * 3 * p::COST_PER_VEO_GEN).round(2))
  end

  it "estimates straight from a draft (defaults: 4 scenes, 10 rounds)" do
    est = described_class.for_draft({"scenes" => 3, "budget" => {"max_rounds_per_scene" => 2}, "cast" => ["kate"],
                                     "background_music" => {"prompt" => "x"}})
    expect(est[:scenes]).to eq(3)
    expect(est[:max_rounds_per_scene]).to eq(2)
    expect(est[:max_total_usd]).to eq((3 * 2 * (p::COST_PER_VEO_GEN + p::COST_PER_IMAGEN_GEN) + p::COST_PER_LYRIA_GEN).round(2))
    expect(described_class.for_draft({})[:max_total_usd]).to eq((4 * 10 * p::COST_PER_VEO_GEN + p::COST_PER_LYRIA_GEN).round(2))
  end

  describe "exposure" do
    require "rack/test"
    require "tmpdir"
    require "json"
    require "arneis"
    require "arneis/web/server"
    require "arneis/project_factory"
    include Rack::Test::Methods

    let(:tmp_out) { Dir.mktmpdir("arneis_budget_web") }

    def app
      Arneis::Web::Server
    end

    before do
      Arneis::Web::Server.set(:out_dir, tmp_out)
      Arneis::Web::Server.reset_state!
    end

    after { FileUtils.rm_rf(tmp_out) }

    it "exposes a live estimate on GET/PATCH /api/drafts/:id that follows scenes x rounds" do
      post "/api/drafts"
      id = JSON.parse(last_response.body)["draft"]["id"]
      get "/api/drafts/#{id}"
      est = JSON.parse(last_response.body)["estimate"]
      expect(est["max_total_usd"]).to eq(described_class.for_draft({"scenes" => 4})[:max_total_usd])

      patch "/api/drafts/#{id}", JSON.generate({scenes: 2, budget: {max_rounds_per_scene: 3}})
      est2 = JSON.parse(last_response.body)["estimate"]
      expect(est2).to include("scenes" => 2, "max_rounds_per_scene" => 3)
      expect(est2["max_total_usd"]).to be < est["max_total_usd"]
      expect(YAML.safe_load_file(File.join(tmp_out, ".drafts", "#{id}.yaml"))).not_to have_key("estimate")
    end

    it "stores the estimate in the created project budget" do
      draft = {"id" => "20261222-aaaaaa", "theme" => "x", "scenes" => 2, "cast" => [],
               "budget" => {"max_rounds_per_scene" => 5},
               "picked_idea" => {"title" => "T", "beats" => [{"description" => "a"}, {"description" => "b"}]}}
      budget = Arneis::ProjectFactory.build(draft)[:state_extras]["budget"]
      expect(budget["max_rounds_per_scene"]).to eq(5)
      expect(budget["estimate_usd"]).to eq(described_class.for_draft(draft)[:max_total_usd])
      expect(budget["first_pass_usd"]).to eq(described_class.for_draft(draft)[:first_pass_usd])
    end
  end
end
