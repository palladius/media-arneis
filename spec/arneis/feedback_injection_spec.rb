require "spec_helper"
require "tmpdir"
require "fileutils"
require "yaml"
require "arneis"

RSpec.describe "Feedback injection, lock protection, and deterministic remux" do
  let(:tmp_dir) { Dir.mktmpdir("arneis_fb_test") }
  let(:yaml_path) { File.join(tmp_dir, "sample_video.yaml") }
  let(:out_dir) { File.join(tmp_dir, "run_01") }

  before do
    File.write(yaml_path, {
      "apiVersion" => "media-arneis.palladius.it/v1",
      "kind" => "VideoProject",
      "metadata" => {"name" => "fb-test", "template" => "VideoProject"},
      "spec" => {
        "project_title" => "Dragon Story",
        "output_filename" => "dragon.mp4",
        "scenes" => [
          {"scene" => 1, "description" => "A sunny castle in the mountains"},
          {"scene" => 2, "description" => "A dark cave with flying creatures"}
        ],
        "background_music" => {"prompt" => "Epic orchestral theme"}
      }
    }.to_yaml)

    project = Arneis::VideoProject.new(yaml_path)
    project.initialize_output(out_dir)

    # Simulate completed scenes and montage
    [1, 2].each do |n|
      dir = File.join(out_dir, "video", "scene_#{n}")
      FileUtils.mkdir_p(dir)
      File.write(File.join(dir, "video.mp4"), "FAKE_VIDEO_#{n}")
    end
    state_file = File.join(out_dir, ".state.yaml")
    state = YAML.load_file(state_file)
    state["scenes"].each { |s| s["status"] = "done" }
    state["background_music"]["status"] = "done"
    state["montage"]["status"] = "done"
    state["status"] = "done"
    File.write(state_file, state.to_yaml)
  end

  after do
    FileUtils.rm_rf(tmp_dir)
  end

  it "records feedback_history, trashes old asset, resets montage, and respects --target without LLM" do
    expect(Arneis::Generator::Gemini).not_to receive(:new)

    cli = Arneis::Cli.new
    cli.options = {prompt: "rifallo senza pipistrelli", target: "scene_2", force: false}
    cli.feedback(out_dir)

    state = YAML.load_file(File.join(out_dir, ".state.yaml"))
    scene2 = state["scenes"].find { |s| s["scene"] == 2 }
    expect(scene2["status"]).to eq("pending")
    expect(scene2["feedback"]).to eq("rifallo senza pipistrelli")
    expect(scene2["feedback_history"].last["text"]).to eq("rifallo senza pipistrelli")
    expect(state["montage"]["status"]).to eq("pending")
    expect(File.exist?(File.join(out_dir, "video", "scene_2", "video.mp4"))).to be(false)
    expect(Dir.glob(File.join(out_dir, ".trash", "*_scene_2", "video.mp4"))).not_to be_empty
  end

  it "refuses to overwrite locked assets unless --force is passed" do
    state_file = File.join(out_dir, ".state.yaml")
    state = YAML.load_file(state_file)
    state["scenes"].find { |s| s["scene"] == 1 }["locked"] = true
    File.write(state_file, state.to_yaml)

    cli = Arneis::Cli.new
    cli.options = {prompt: "make it darker", target: "scene_1", force: false}
    cli.feedback(out_dir)

    state_after = YAML.load_file(state_file)
    scene1 = state_after["scenes"].find { |s| s["scene"] == 1 }
    expect(scene1["status"]).to eq("done")
    expect(File.exist?(File.join(out_dir, "video", "scene_1", "video.mp4"))).to be(true)
  end

  it "injects director feedback from .state.yaml into the Gemini prompt on resume" do
    state_file = File.join(out_dir, ".state.yaml")
    state = YAML.load_file(state_file)
    scene2 = state["scenes"].find { |s| s["scene"] == 2 }
    scene2["status"] = "pending"
    scene2["feedback"] = "no bats, add a friendly golden dragon"
    File.write(state_file, state.to_yaml)

    captured_prompts = []
    gemini_double = instance_double(Arneis::Generator::Gemini)
    allow(Arneis::Generator::Gemini).to receive(:new).and_return(gemini_double)
    allow(gemini_double).to receive(:generate) do |prompt, **_opts|
      captured_prompts << prompt
      {content: "Enhanced prompt without bats"}
    end

    veo_double = instance_double(Arneis::Generator::Veo)
    allow(Arneis::Generator::Veo).to receive(:new).and_return(veo_double)
    allow(veo_double).to receive(:generate).and_return({status: "done"})

    marketing_double = instance_double(Arneis::Generator::Marketing)
    allow(Arneis::Generator::Marketing).to receive(:new).and_return(marketing_double)
    allow(marketing_double).to receive(:generate_all)

    gif_double = instance_double(Arneis::Generator::Gif)
    allow(Arneis::Generator::Gif).to receive(:new).and_return(gif_double)
    allow(gif_double).to receive(:generate)

    allow(Arneis::Validator).to receive(:validate_and_rename!).and_return({success: true})

    project = Arneis::VideoProject.new(yaml_path)
    project.instance_variable_set(:@output_path, out_dir)
    project.process(async: false, dryrun: false)

    expect(captured_prompts.any? { |p| p.include?("no bats, add a friendly golden dragon") }).to be(true)
  end

  it "remuxes deterministically respecting reordered scenes in .state.yaml" do
    state_file = File.join(out_dir, ".state.yaml")
    state = YAML.load_file(state_file)
    state["scenes"].reverse! # Scene 2 first, then Scene 1
    File.write(state_file, state.to_yaml)

    project = Arneis::VideoProject.new(yaml_path)
    project.instance_variable_set(:@output_path, out_dir)
    res = project.remux!(dryrun: true)

    expect(res[:success]).to be(true)
    expect(File.exist?("#{project.primary_artifact}.mock")).to be(true)
  end
end
