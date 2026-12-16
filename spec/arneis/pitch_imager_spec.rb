require "spec_helper"
require "tmpdir"
require "fileutils"
require "arneis/pitch_imager"

RSpec.describe Arneis::PitchImager do
  let(:dir) { Dir.mktmpdir("arneis_pitch_imgs") }
  let(:calls) { Queue.new }
  # Fake Imagen: writes a tiny PNG, records args (no Vertex calls).
  let(:imagen) do
    q = calls
    Class.new do
      define_method(:generate) do |prompt, output_file, **kw|
        q << kw.merge(prompt: prompt, output_file: output_file, thread: Thread.current.object_id)
        sleep 0.05
        File.binwrite(output_file, "\x89PNG\r\n\x1a\nFAKE")
        {status: "done"}
      end
    end.new
  end
  let(:imager) { described_class.new(imagen: imagen, max_parallel: 4) }

  after { FileUtils.rm_rf(dir) }

  def card(n)
    {id: "idea-00000#{n}", title: "Idea #{n}", logline: "Logline #{n}", tone: "Noir",
     beats: (1..4).map { |i| {title: "B#{i}", description: "Action #{i}", line: "Line #{i}"} }}
  end

  it "generates one image per card in parallel, cached as pitch_<n>.png, and returns image_url" do
    cards = (1..3).map { |n| card(n) }
    out = imager.illustrate(cards, dir: dir, url_prefix: "/drafts/d1/pitch")
    expect(out.map { |c| c[:image_url] }).to eq(%w[/drafts/d1/pitch/pitch_1.png /drafts/d1/pitch/pitch_2.png /drafts/d1/pitch/pitch_3.png])
    expect(Dir.children(dir).sort).to eq(%w[pitch_1.png pitch_2.png pitch_3.png])
    recorded = Array.new(calls.size) { calls.pop }
    expect(recorded.map { |r| r[:thread] }.uniq.size).to be > 1
    expect(recorded.map { |r| r[:model] }.uniq).to eq([Arneis::ModelCatalog.default_id("image", "gemini-nano-banana-2.1")])
    expect(recorded.all? { |r| r[:vertex] == true && r[:aspect_ratio] == "16:9" }).to be true
  end

  it "alternates mood poster and 4-beat storyboard schema prompts built from the card" do
    imager.illustrate([card(1), card(2)], dir: dir, url_prefix: "/x")
    prompts = Array.new(calls.size) { calls.pop }.sort_by { |r| r[:output_file] }.map { |r| r[:prompt] }
    expect(prompts[0]).to include("poster", "Idea 1", "Logline 1")
    expect(prompts[1]).to match(/storyboard/i)
    expect(prompts[1]).to include("Action 1", "Action 4")
  end

  it "passes cast photos as reference images (capped)" do
    refs = (1..10).map { |i| "/tmp/ref#{i}.jpg" }
    imager.illustrate([card(1)], dir: dir, url_prefix: "/x", reference_images: refs)
    expect(calls.pop[:reference_images]).to eq(refs.first(described_class::MAX_REFS))
  end

  it "keeps cards that already have a cached image and never overwrites existing files" do
    File.binwrite(File.join(dir, "pitch_1.png"), "OLD")
    kept = card(9).merge(image_url: "/x/pitch_1.png")
    out = imager.illustrate([kept, card(2)], dir: dir, url_prefix: "/x")
    expect(out[0][:image_url]).to eq("/x/pitch_1.png")
    expect(out[1][:image_url]).to eq("/x/pitch_2.png")
    expect(File.binread(File.join(dir, "pitch_1.png"))).to eq("OLD")
    expect(calls.size).to eq(1)
  end

  it "records an error instead of failing the batch when a generation produces no file" do
    broken = Class.new { def generate(*, **) = {status: "mocked"} }.new
    out = described_class.new(imagen: broken).illustrate([card(1)], dir: dir, url_prefix: "/x")
    expect(out[0][:image_url]).to be_nil
    expect(out[0][:image_error]).to match(/no image/i)
  end
end
