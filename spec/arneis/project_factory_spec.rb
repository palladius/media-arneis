require "spec_helper"
require "tmpdir"
require "fileutils"
require "yaml"
require "arneis"
require "arneis/project_factory"

RSpec.describe Arneis::ProjectFactory do
  let(:tmp_out) { Dir.mktmpdir("arneis_factory") }

  after { FileUtils.rm_rf(tmp_out) }

  let(:picked) do
    {"id" => "idea-abc123", "title" => "Operazione Torta", "logline" => "Kids steal the cake", "tone" => "Action trailer",
     "beats" => [
       {"title" => "Il Piano", "description" => "Kids draw a heist plan on a napkin", "line" => "Stanotte si colpisce."},
       {"title" => "Il Colpo", "description" => "Kids crawl under the table towards the cake", "line" => ""},
       {"title" => "La Fuga", "description" => "The dog chases the kids holding the cake", "line" => "Via!"}
     ]}
  end

  let(:draft) do
    {
      "id" => "20261222-abc123", "kind" => "VideoProject", "status" => "draft", "title" => "", "theme" => "Compleanno di papà",
      "scenes" => 3, "languages" => ["it"], "tone" => ["Action trailer"], "cast" => %w[alessandro yukihiro],
      "scene_cast" => {"3" => []},
      "picked_idea" => picked,
      "models" => {"text" => "gemini-4-hydrogen", "video" => Arneis::ModelCatalog.default_id("video"), "image" => "gemini-nano-banana-2.1"},
      "budget" => {"max_rounds_per_scene" => 3},
      "critics" => {"plot" => {"enabled" => true, "threshold" => 9}, "likeness" => {"enabled" => true, "threshold" => 8.5},
                    "graphics" => {"enabled" => false, "threshold" => 8}},
      "trailer_title" => "OPERAZIONE TORTA", "end_text" => "Buon compleanno, papà!",
      "background_music" => {"prompt" => "Cheesy heist brass score"},
      "style" => {"music_volume" => 0.3, "transition_sec" => 0.4}
    }
  end

  describe ".build" do
    it "produces a VideoProject spec that passes VideoProjectContract" do
      built = described_class.build(draft)
      spec = built[:spec]
      result = Arneis::Schema::VideoProjectContract.new.call(spec)
      expect(result.errors.to_h).to eq({})
      expect(spec).to include("apiVersion" => "media-arneis.palladius.it/v1", "kind" => "VideoProject")
      expect(spec["metadata"]["name"]).to eq("operazione-torta")
      s = spec["spec"]
      expect(s["project_title"]).to eq("Operazione Torta")
      expect(s["characters"]).to eq(%w[alessandro yukihiro])
      expect(s["trailer_title"]).to eq("OPERAZIONE TORTA")
      expect(s["end_text"]).to eq("Buon compleanno, papà!")
      expect(s["background_music"]).to eq("prompt" => "Cheesy heist brass score")
      expect(s["music_volume"]).to eq(0.3)
      expect(s["transition_sec"]).to eq(0.4)
      expect(s["output_filename"]).to eq("operazione-torta.mp4")
    end

    it "turns beats into 8-second scenes with title, description (incl. dialogue line) and per-scene cast" do
      scenes = described_class.build(draft)[:spec]["spec"]["scenes"]
      expect(scenes.map { |x| x["scene"] }).to eq([1, 2, 3])
      expect(scenes[0]["title"]).to eq("Il Piano")
      expect(scenes[0]["description"]).to start_with("8-second")
      expect(scenes[0]["description"]).to include("Kids draw a heist plan", "\"Stanotte si colpisce.\"")
      expect(scenes[1]["description"]).not_to include("Line")
      expect(scenes[0]).not_to have_key("characters") # default: whole cast
      expect(scenes[2]["characters"]).to eq([])
    end

    it "prefers an edited draft storyboard over the picked card and caps to the scene count" do
      d = draft.merge("scenes" => 2, "storyboard" => [
        {"title" => "A", "description" => "8-second shot of A", "line" => "Ciao", "characters" => ["yukihiro"]},
        {"title" => "B", "description" => "Shot of B"}, {"title" => "C", "description" => "Shot of C"}
      ])
      scenes = described_class.build(d)[:spec]["spec"]["scenes"]
      expect(scenes.map { |x| x["title"] }).to eq(%w[A B])
      expect(scenes[0]["description"]).to eq("8-second shot of A Dialogue: \"Ciao\"")
      expect(scenes[0]["characters"]).to eq(["yukihiro"])
    end

    it "builds a .state.yaml payload with cast, models, budget, critics config and wizard provenance" do
      state = described_class.build(draft)[:state_extras]
      expect(state["characters"]).to eq(%w[alessandro yukihiro])
      expect(state["models"]).to include("video" => Arneis::ModelCatalog.default_id("video"), "image" => "gemini-nano-banana-2.1")
      expect(state["models"]["keyframe"]).to eq("gemini-nano-banana-2.1")
      expect(state["budget"]).to include("max_rounds_per_scene" => 3)
      expect(state["critics"]["likeness"]).to eq("enabled" => true, "threshold" => 8.5)
      expect(state["wizard"]).to include("draft_id" => "20261222-abc123", "theme" => "Compleanno di papà", "logline" => "Kids steal the cake")
    end

    it "raises Invalid without any storyboard" do
      expect { described_class.build(draft.merge("picked_idea" => nil)) }.to raise_error(described_class::Invalid, /storyboard/)
    end

    it "falls back to the theme for the title and slugifies accents safely" do
      d = draft.merge("picked_idea" => picked.merge("title" => ""), "title" => "")
      built = described_class.build(d)
      expect(built[:spec]["spec"]["project_title"]).to eq("Compleanno di papà")
      expect(built[:slug]).to eq("compleanno-di-papa")
    end
  end

  describe ".create!" do
    it "writes out/<ts>_<slug>/ with the spec YAML and a resumable .state.yaml" do
      res = described_class.create!(draft, out_dir: tmp_out, now: Time.new(2026, 12, 22, 12, 30, 0))
      expect(res[:project_id]).to eq("20261222_123000_operazione-torta")
      dir = File.join(tmp_out, res[:project_id])
      yaml = YAML.load_file(File.join(dir, "operazione-torta.yaml"))
      expect(yaml["kind"]).to eq("VideoProject")
      state = YAML.load_file(File.join(dir, ".state.yaml"))
      expect(state["status"]).to eq("initialized")
      expect(state["scenes"].map { |x| x["status"] }).to eq(%w[pending pending pending])
      expect(state["background_music"]).to include("status" => "pending")
      expect(state["characters"]).to eq(%w[alessandro yukihiro])
      expect(state["critics"]["plot"]["threshold"]).to eq(9)
      expect(Arneis::Schema.validate_template(File.join(dir, "operazione-torta.yaml"))[:success]).to be true
    end

    it "never overwrites an existing project folder" do
      t = Time.new(2026, 12, 22, 12, 30, 0)
      a = described_class.create!(draft, out_dir: tmp_out, now: t)
      b = described_class.create!(draft, out_dir: tmp_out, now: t)
      expect(b[:project_id]).not_to eq(a[:project_id])
      expect(b[:project_id]).to start_with("20261222_123000_operazione-torta")
    end
  end
end
