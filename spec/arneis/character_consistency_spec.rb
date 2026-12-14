require "spec_helper"
require "tmpdir"
require "fileutils"
require "yaml"
require "arneis"

RSpec.describe "VideoProject character consistency (keyframe -> image-to-video)" do
  let(:tmp_dir) { Dir.mktmpdir("arneis_cc_test") }
  let(:yaml_path) { File.join(tmp_dir, "birthday.yaml") }
  let(:out_dir) { File.join(tmp_dir, "run_01") }
  let(:state_file) { File.join(out_dir, ".state.yaml") }
  let(:refs) do
    (1..3).map do |i|
      path = File.join(tmp_dir, "ref_#{i}.png")
      File.write(path, "PNG#{i}")
      path
    end
  end
  let(:riccardo) do
    instance_double(Arneis::Character, id: "riccardo", name: "Riccardo",
      prompt_context: "Character Name: Riccardo. Visual Look: glasses",
      identity_notes: "CLEAN-SHAVEN face: absolutely no beard, no mustache, no stubble.",
      consistency_images: refs)
  end
  let(:spec_characters) { ["riccardo"] }
  let(:scenes) do
    [
      {"scene" => 1, "description" => "Riccardo blows out birthday candles"},
      {"scene" => 2, "description" => "Fireworks over the lake", "characters" => []}
    ]
  end

  let(:gemini_prompts) { [] }
  let(:imagen_calls) { [] }
  let(:veo_calls) { [] }
  let(:imagen_double) { instance_double(Arneis::Generator::Imagen) }
  let(:veo_double) { instance_double(Arneis::Generator::Veo) }

  before do
    spec = {"project_title" => "Ricc Birthday", "output_filename" => "bday.mp4", "scenes" => scenes}
    spec["characters"] = spec_characters if spec_characters
    File.write(yaml_path, {
      "apiVersion" => "media-arneis.palladius.it/v1",
      "kind" => "VideoProject",
      "metadata" => {"name" => "cc-test", "template" => "VideoProject"},
      "spec" => spec
    }.to_yaml)

    allow(Arneis::Character).to receive(:find).with("riccardo").and_return(riccardo)

    gemini_double = instance_double(Arneis::Generator::Gemini)
    allow(Arneis::Generator::Gemini).to receive(:new).and_return(gemini_double)
    allow(gemini_double).to receive(:generate) do |prompt, **opts|
      gemini_prompts << {prompt: prompt, system: opts[:system_instruction]}
      {content: "Enhanced prompt"}
    end

    allow(Arneis::Generator::Imagen).to receive(:new).and_return(imagen_double)
    allow(imagen_double).to receive(:generate) do |prompt, output, **opts|
      imagen_calls << {prompt: prompt, output: output, opts: opts}
      FileUtils.mkdir_p(File.dirname(output))
      File.write(output, "KEYFRAME")
      {status: "done"}
    end

    allow(Arneis::Generator::Veo).to receive(:new).and_return(veo_double)
    allow(veo_double).to receive(:generate) do |prompt, output, **opts|
      veo_calls << {prompt: prompt, output: output, opts: opts}
      FileUtils.mkdir_p(File.dirname(output))
      File.write(output, "VIDEO")
      {status: "done"}
    end

    # The VideoProject template hydrates a background_music block: never hit real Lyria in unit tests
    lyria_double = instance_double(Arneis::Generator::Lyria)
    allow(Arneis::Generator::Lyria).to receive(:new).and_return(lyria_double)
    allow(lyria_double).to receive(:generate)

    marketing_double = instance_double(Arneis::Generator::Marketing)
    allow(Arneis::Generator::Marketing).to receive(:new).and_return(marketing_double)
    allow(marketing_double).to receive(:generate_all)
    gif_double = instance_double(Arneis::Generator::Gif)
    allow(Arneis::Generator::Gif).to receive(:new).and_return(gif_double)
    allow(gif_double).to receive(:generate)
    allow(Arneis::Validator).to receive(:validate_and_rename!).and_return({success: true})
  end

  after { FileUtils.rm_rf(tmp_dir) }

  def build_project
    project = Arneis::VideoProject.new(yaml_path)
    project.initialize_output(out_dir)
    project
  end

  def run!(project)
    project.process(async: false, dryrun: false, eval: false)
  rescue
    nil # failures are asserted through .state.yaml
  end

  def scene_state(num)
    YAML.load_file(state_file)["scenes"].find { |s| s["scene"] == num }
  end

  it "generates a keyframe from reference photos and feeds it to Veo as the first frame" do
    run!(build_project)

    expect(imagen_calls.size).to eq(1)
    call = imagen_calls.first
    expect(call[:output]).to eq(File.join(out_dir, "video", "scene_1", "keyframe.png"))
    expect(call[:opts][:reference_images]).to eq(refs)
    expect(call[:opts][:aspect_ratio]).to eq("16:9")
    expect(call[:opts][:vertex]).to be(true)
    expect(call[:prompt]).to include("Riccardo blows out birthday candles")
    expect(call[:prompt]).to match(/MUST match the reference photos EXACTLY/)
    expect(call[:prompt]).to include("CLEAN-SHAVEN")
    expect(call[:opts][:identity_note]).to include("CLEAN-SHAVEN")

    scene1_veo = veo_calls.find { |c| c[:output].include?("scene_1") }
    expect(scene1_veo[:opts][:image]).to eq(call[:output])
    expect(gemini_prompts.first[:prompt]).to include("FIRST FRAME PROVIDED")

    s1 = scene_state(1)
    expect(s1["keyframe"]).to eq("video/scene_1/keyframe.png")
    expect(s1["characters"]).to eq(["riccardo"])
    expect(s1["keyframe_model"]).to eq(Arneis::Models::IMAGEN_DEFAULT)
    expect(s1["model"]).not_to be_nil
  end

  it "keeps plain text-to-video for scenes without characters" do
    run!(build_project)

    scene2_veo = veo_calls.find { |c| c[:output].include?("scene_2") }
    expect(scene2_veo[:opts]).not_to have_key(:image)
    expect(imagen_calls.map { |c| c[:output] }.grep(/scene_2/)).to be_empty
    expect(scene_state(2)["characters"]).to eq([])
    expect(scene_state(2)).not_to have_key("keyframe")
  end

  it "marks the scene failed and never calls Veo when the keyframe stage fails" do
    allow(imagen_double).to receive(:generate).and_raise("RESOURCE_EXHAUSTED nano banana")
    run!(build_project)

    expect(veo_calls.map { |c| c[:output] }.grep(/scene_1/)).to be_empty
    s1 = scene_state(1)
    expect(s1["status"]).to eq("failed")
    expect(s1["error"]).to include("Keyframe generation failed")
  end

  it "treats a mocked (fallback) keyframe as a failure outside dryrun" do
    allow(imagen_double).to receive(:generate).and_return({status: "mocked"})
    run!(build_project)

    expect(veo_calls.map { |c| c[:output] }.grep(/scene_1/)).to be_empty
    expect(scene_state(1)["status"]).to eq("failed")
  end

  it "flows director feedback into the keyframe prompt" do
    project = build_project
    state = YAML.load_file(state_file)
    state["scenes"].find { |s| s["scene"] == 1 }["feedback"] = "wear a red party hat"
    File.write(state_file, state.to_yaml)
    run!(project)

    expect(imagen_calls.first[:prompt]).to include("wear a red party hat")
  end

  context "with a Studio runtime override in .state.yaml" do
    let(:scenes) { [{"scene" => 1, "description" => "Riccardo blows out birthday candles"}] }

    it "an empty characters array disables keyframes" do
      project = build_project
      state = YAML.load_file(state_file)
      state["characters"] = []
      File.write(state_file, state.to_yaml)
      run!(project)

      expect(imagen_calls).to be_empty
      expect(veo_calls.first[:opts]).not_to have_key(:image)
    end

    context "when the spec has no characters" do
      let(:spec_characters) { nil }

      it "the state characters enable keyframes" do
        project = build_project
        state = YAML.load_file(state_file)
        state["characters"] = ["riccardo"]
        File.write(state_file, state.to_yaml)
        run!(project)

        expect(imagen_calls.size).to eq(1)
        expect(veo_calls.first[:opts][:image]).to end_with("keyframe.png")
      end
    end
  end

  describe Arneis::Schema::VideoProjectContract do
    it "accepts characters at spec and scene level" do
      data = {
        "apiVersion" => "media-arneis.palladius.it/v1", "kind" => "VideoProject",
        "metadata" => {"name" => "x"},
        "spec" => {"project_title" => "T", "characters" => ["riccardo"],
                   "scenes" => [{"scene" => 1, "description" => "d", "characters" => []}]}
      }
      expect(described_class.new.call(data)).to be_success
    end
  end

  describe "Arneis::Character#consistency_images" do
    it "is sorted and capped deterministically" do
      dir = File.join(tmp_dir, "chars", "zed")
      FileUtils.mkdir_p(dir)
      %w[h g f e d c b a].each { |n| File.write(File.join(dir, "#{n}.png"), n) }
      File.write(File.join(dir, "character.yaml"), {"name" => "Zed", "consistency_images" => "."}.to_yaml)
      imgs = Arneis::Character.new(File.join(dir, "character.yaml")).consistency_images
      expect(imgs.map { |f| File.basename(f) }).to eq(%w[a.png b.png c.png d.png e.png f.png])
    end
  end
end
