require "spec_helper"
require "arneis"
require "tmpdir"
require "open3"

RSpec.describe Arneis::Montage do
  def ffmpeg!(*args)
    _out, err, status = Open3.capture3("ffmpeg", "-y", "-hide_banner", "-loglevel", "error", *args)
    raise "ffmpeg fixture failed: #{err}" unless status.success?
  end

  def stream_types(path)
    out, _err, _st = Open3.capture3("ffprobe", "-v", "error", "-show_entries", "stream=codec_type",
      "-of", "csv=p=0", path)
    out.split.uniq
  end

  # rubocop:disable RSpec/InstanceVariable
  before(:all) do
    @dir = Dir.mktmpdir("arneis_montage")
    @with_audio = File.join(@dir, "a.mp4")
    @no_audio = File.join(@dir, "b.mp4")
    @music = File.join(@dir, "music.wav")
    ffmpeg!("-f", "lavfi", "-i", "testsrc=size=320x180:rate=24:duration=1.5",
      "-f", "lavfi", "-i", "sine=frequency=440:duration=1.5",
      "-c:v", "libx264", "-preset", "ultrafast", "-pix_fmt", "yuv420p", "-c:a", "aac", "-shortest", @with_audio)
    ffmpeg!("-f", "lavfi", "-i", "testsrc2=size=240x180:rate=30:duration=1",
      "-c:v", "libx264", "-preset", "ultrafast", "-pix_fmt", "yuv420p", @no_audio)
    ffmpeg!("-f", "lavfi", "-i", "sine=frequency=220:duration=1", @music)
  end

  after(:all) { FileUtils.rm_rf(@dir) }

  let(:clips) do
    [
      {id: "scene_1", path: @with_audio, in_sec: 0.25, out_sec: 1.25, label: "with audio"},
      {id: "scene_2", path: @no_audio, in_sec: 0.0, out_sec: nil, label: "no audio"}
    ]
  end

  it "probes durations" do
    expect(described_class.probe_duration(@no_audio)).to be_within(0.1).of(1.0)
    expect(described_class.probe_duration(File.join(@dir, "nope.mp4"))).to be_nil
  end

  it "renders title card, trimmed clips with transitions, music and end card" do
    out = File.join(@dir, "final.mp4")
    res = described_class.new(clips: clips, output: out,
      title: "OPERAZIONE: 100% 'Arneis' [test], ok; \\fine", subtitle: "Trailer IT",
      end_text: "Buon compleanno!", music: @music, music_volume: 0.25,
      transition_sec: 0.3, card_sec: 1.0, resolution: "320x180", fps: 24).render

    expect(res[:error]).to be_nil
    expect(res[:success]).to be true
    expect(File).to exist(out)
    # 1.0 title + 1.0 + 1.0 clips + 1.0 end - 3 * 0.3 overlaps = 3.1
    expect(described_class.probe_duration(out)).to be_within(0.6).of(3.1)
    expect(stream_types(out)).to include("video", "audio")
    expect(res[:command].first).to eq("ffmpeg")
    graph = res[:command][res[:command].index("-filter_complex") + 1]
    expect(graph).to include("xfade", "acrossfade", "anullsrc", "drawtext", "amix")
  end

  it "uses concat for hard cuts without cards or music" do
    out = File.join(@dir, "cuts.mp4")
    res = described_class.new(clips: clips, output: out, transition_sec: 0,
      resolution: "320x180").render
    expect(res[:success]).to be true
    expect(res[:command].join(" ")).to include("concat=n=2")
    expect(described_class.probe_duration(out)).to be_within(0.4).of(2.0)
    expect(stream_types(out)).to include("video", "audio")
  end

  it "dryrun writes a .mock with the command and runs nothing" do
    out = File.join(@dir, "dry.mp4")
    res = described_class.new(clips: clips, output: out, title: "T", dryrun: true).render
    expect(res[:success]).to be true
    expect(File).not_to exist(out)
    expect(File.read("#{out}.mock")).to include("ffmpeg", "-filter_complex")
    expect(res[:command]).to include("-filter_complex")
  end

  it "fails fast on a missing clip without running ffmpeg" do
    expect(Open3).not_to receive(:capture3).with("ffmpeg", any_args)
    res = described_class.new(clips: [{id: "ghost", path: File.join(@dir, "ghost.mp4")}],
      output: File.join(@dir, "x.mp4")).render
    expect(res[:success]).to be false
    expect(res[:error]).to start_with("Missing clip ghost")
  end
  # rubocop:enable RSpec/InstanceVariable
end
