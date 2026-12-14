# Arneis::Montage - Final trailer assembler.
#
# Builds ONE deterministic ffmpeg invocation (argv array, never a shell string)
# that stitches: optional title card -> trimmed scene clips (timeline order) ->
# optional end card, joined with xfade/acrossfade (or concat for hard cuts),
# with optional background music looped, ducked and mixed UNDER clip audio.
#
#   Arneis::Montage.new(clips: [...], output: "/abs/final.mp4", title: "...").render
#   # => {success:, output:, duration_sec:, error:, command: [argv...]}

require "open3"
require "fileutils"

module Arneis
  class Montage
    DEFAULT_CLIP_SEC = 8.0
    CARD_FADE_SEC = 0.5
    MUSIC_FADE_OUT_SEC = 2.0
    AMBER = "0xFFBF00"
    FALLBACK_FONTS = [
      "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
      "/usr/share/fonts/TTF/DejaVuSans-Bold.ttf",
      "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
      "/Library/Fonts/Arial Bold.ttf"
    ].freeze

    attr_reader :clips, :output, :title, :subtitle, :end_text, :music,
      :music_volume, :transition_sec, :card_sec, :width, :height, :fps, :dryrun

    def initialize(clips:, output:, title: nil, subtitle: nil, end_text: nil,
      music: nil, music_volume: 0.25, transition_sec: 0.5, card_sec: 2.5,
      resolution: "1280x720", fps: 24, dryrun: false)
      @clips = Array(clips).map { |c| c.transform_keys(&:to_sym) }
      @output = output.to_s
      @title = blank?(title) ? nil : title.to_s
      @subtitle = blank?(subtitle) ? nil : subtitle.to_s
      @end_text = blank?(end_text) ? nil : end_text.to_s
      @music = (!blank?(music) && File.file?(music.to_s)) ? music.to_s : nil
      @music_volume = music_volume.to_f
      @transition_sec = [transition_sec.to_f, 0.0].max
      @card_sec = card_sec.to_f
      @width, @height = resolution.to_s.split("x").map(&:to_i)
      @fps = fps.to_i
      @dryrun = dryrun
    end

    # Duration of a media file in seconds (Float) via ffprobe, or nil.
    def self.probe_duration(path)
      return nil unless path && File.file?(path.to_s)
      out, _err, status = Open3.capture3("ffprobe", "-v", "error", "-show_entries",
        "format=duration", "-of", "default=noprint_wrappers=1:nokey=1", path.to_s)
      return nil unless status.success?
      val = Float(out.strip, exception: false)
      (val && val > 0) ? val : nil
    rescue Errno::ENOENT
      nil
    end

    # True if the file has at least one audio stream.
    def self.audio_stream?(path)
      out, _err, status = Open3.capture3("ffprobe", "-v", "error", "-select_streams", "a",
        "-show_entries", "stream=index", "-of", "csv=p=0", path.to_s)
      status.success? && !out.strip.empty?
    rescue Errno::ENOENT
      false
    end

    # Escapes text for a drawtext option value inside a -filter_complex graph.
    # Level 1 (option value): \ ' : ; level 2 (filtergraph): \ ' [ ] , ;
    # Percent signs are neutralised by expansion=none on the filter itself.
    def self.escape_drawtext(text)
      lvl1 = text.to_s.gsub(/[\r\n]+/, " ").gsub(/[\\':]/) { |c| "\\#{c}" }
      lvl1.gsub(/[\\'\[\],;]/) { |c| "\\#{c}" }
    end

    def self.bold_font
      @bold_font ||= begin
        out, _err, status = Open3.capture3("fc-match", "-f", "%{file}", "DejaVu Sans:bold")
        (status.success? && File.file?(out.strip)) ? out.strip : FALLBACK_FONTS.find { |f| File.file?(f) }
      rescue Errno::ENOENT
        FALLBACK_FONTS.find { |f| File.file?(f) }
      end
    end

    def render
      error = validate
      return result(false, error: error) if error

      @command = build_command
      FileUtils.mkdir_p(File.dirname(output))

      if dryrun
        File.write("#{output}.mock", "# Arneis::Montage dryrun\n#{@command.join(" ")}\n")
        return result(true)
      end

      _out, err, status = Open3.capture3(*@command)
      unless status.success? && File.file?(output)
        tail = err.to_s.lines.last(8).join.strip
        return result(false, error: "ffmpeg failed (exit #{status.exitstatus}): #{tail}")
      end
      result(true, duration_sec: self.class.probe_duration(output) || @total)
    rescue => e
      result(false, error: "#{e.class}: #{e.message}")
    end

    # Public for inspection/tests: the full ffmpeg argv.
    def build_command
      segments = build_segments
      t = effective_transition(segments)
      graph = []
      inputs = []

      segments.each_with_index do |seg, k|
        if seg[:type] == :clip
          idx = inputs.size
          inputs.push("-i", seg[:path])
          graph.concat(clip_filters(seg, idx / 2, k))
        else
          graph.concat(card_filters(seg, k))
        end
      end

      @total = segments.sum { |s| s[:duration] } - t * (segments.size - 1)
      vlast, alast = join_filters(graph, segments, t)

      if music
        music_idx = inputs.size / 2
        inputs.push("-stream_loop", "-1", "-i", music)
        fade_st = [@total - MUSIC_FADE_OUT_SEC, 0].max
        graph << "[#{music_idx}:a]aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo," \
                 "atrim=0:#{f(@total)},asetpts=PTS-STARTPTS,volume=#{f(music_volume)}," \
                 "afade=t=out:st=#{f(fade_st)}:d=#{f([MUSIC_FADE_OUT_SEC, @total].min)}[mus]"
        graph << "[#{alast}][mus]amix=inputs=2:duration=first:dropout_transition=0:normalize=0[aout]"
        alast = "aout"
      end

      ["ffmpeg", "-nostdin", "-y", "-hide_banner", "-loglevel", "error", *inputs,
        "-filter_complex", graph.join(";"),
        "-map", "[#{vlast}]", "-map", "[#{alast}]",
        "-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-pix_fmt", "yuv420p",
        "-r", fps.to_s, "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2",
        "-t", f(@total), "-movflags", "+faststart", output]
    end

    private

    def validate
      return "No clips given" if clips.empty?
      return "Output path missing" if output.empty?
      return "Invalid resolution" unless width.to_i > 0 && height.to_i > 0 && fps > 0
      clips.each do |c|
        return "Missing clip #{c[:id]}: #{c[:path]}" unless c[:path] && File.file?(c[:path].to_s)
      end
      nil
    end

    def build_segments
      segs = []
      segs << {type: :card, main: title, sub: subtitle, duration: card_sec} if title
      clips.each do |c|
        probed = self.class.probe_duration(c[:path])
        in_sec = [c[:in_sec].to_f, 0.0].max
        full = probed || DEFAULT_CLIP_SEC
        out_sec = c[:out_sec].nil? ? full : [c[:out_sec].to_f, full].min
        dur = out_sec - in_sec
        dur = [full - in_sec, 0.1].max if dur <= 0
        segs << {type: :clip, path: c[:path].to_s, in: in_sec, out: in_sec + dur, duration: dur,
                 audio: probed ? self.class.audio_stream?(c[:path]) : false}
      end
      segs << {type: :card, main: end_text, sub: nil, duration: card_sec} if end_text
      segs
    end

    def effective_transition(segments)
      return 0.0 if segments.size < 2 || transition_sec <= 0
      [transition_sec, segments.map { |s| s[:duration] }.min * 0.45].min
    end

    def normalize_video
      "scale=#{width}:#{height}:force_original_aspect_ratio=decrease," \
        "pad=#{width}:#{height}:(ow-iw)/2:(oh-ih)/2:color=black,setsar=1,fps=#{fps},format=yuv420p"
    end

    def audio_fmt
      "aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo"
    end

    def silent_audio(dur, label)
      "anullsrc=channel_layout=stereo:sample_rate=48000,atrim=0:#{f(dur)},asetpts=PTS-STARTPTS,#{audio_fmt}[#{label}]"
    end

    def clip_filters(seg, idx, k)
      d = seg[:duration]
      v = "[#{idx}:v]trim=start=#{f(seg[:in])}:end=#{f(seg[:out])},setpts=PTS-STARTPTS," \
          "#{normalize_video},tpad=stop_mode=clone:stop_duration=#{f(d)},trim=0:#{f(d)},setpts=PTS-STARTPTS[v#{k}]"
      a = if seg[:audio]
        "[#{idx}:a]atrim=start=#{f(seg[:in])}:end=#{f(seg[:out])},asetpts=PTS-STARTPTS," \
          "#{audio_fmt},apad,atrim=0:#{f(d)},asetpts=PTS-STARTPTS[a#{k}]"
      else
        silent_audio(d, "a#{k}")
      end
      [v, a]
    end

    def card_filters(seg, k)
      d = seg[:duration]
      font = self.class.bold_font
      fontopt = font ? "fontfile=#{self.class.escape_drawtext(font)}:" : ""
      title_size = fit_font_size(seg[:main], height / 9.0)
      sub_size = fit_font_size(seg[:sub], height / 22.0)
      main_y = seg[:sub] ? "(h-text_h)/2-#{(height * 0.05).round}" : "(h-text_h)/2"
      chain = "color=c=black:s=#{width}x#{height}:r=#{fps}:d=#{f(d)},format=yuv420p," \
              "drawtext=#{fontopt}expansion=none:text=#{self.class.escape_drawtext(seg[:main])}:" \
              "fontcolor=white:fontsize=#{title_size}:x=(w-text_w)/2:y=#{main_y}"
      if seg[:sub]
        chain += ",drawtext=#{fontopt}expansion=none:text=#{self.class.escape_drawtext(seg[:sub])}:" \
                 "fontcolor=#{AMBER}:fontsize=#{sub_size}:x=(w-text_w)/2:y=h/2+#{(height * 0.06).round}"
      end
      fade = [CARD_FADE_SEC, d / 3.0].min
      chain += ",fade=t=in:st=0:d=#{f(fade)},fade=t=out:st=#{f(d - fade)}:d=#{f(fade)},setsar=1[v#{k}]"
      [chain, silent_audio(d, "a#{k}")]
    end

    # Appends join filters; returns [video_label, audio_label].
    def join_filters(graph, segments, t)
      n = segments.size
      return ["v0", "a0"] if n == 1

      if t <= 0
        ins = (0...n).map { |k| "[v#{k}][a#{k}]" }.join
        graph << "#{ins}concat=n=#{n}:v=1:a=1[vj][aj]"
        return ["vj", "aj"]
      end

      vprev = "v0"
      aprev = "a0"
      length = segments[0][:duration]
      (1...n).each do |k|
        offset = length - t
        graph << "[#{vprev}][v#{k}]xfade=transition=fade:duration=#{f(t)}:offset=#{f(offset)}[vx#{k}]"
        graph << "[#{aprev}][a#{k}]acrossfade=d=#{f(t)}:c1=tri:c2=tri[ax#{k}]"
        vprev = "vx#{k}"
        aprev = "ax#{k}"
        length = length + segments[k][:duration] - t
      end
      [vprev, aprev]
    end

    # Shrinks the font so the line fits ~90% of the frame width (bold glyph ~0.62em).
    def fit_font_size(text, max_size)
      chars = [text.to_s.length, 1].max
      [max_size, (width * 0.9) / (chars * 0.62)].min.floor.clamp(8, 1000)
    end

    def result(success, error: nil, duration_sec: nil)
      {success: success, output: output, duration_sec: duration_sec || (success ? @total : nil),
       error: error, command: @command || []}
    end

    def f(num)
      format("%.3f", num.to_f)
    end

    def blank?(val)
      val.nil? || val.to_s.strip.empty?
    end
  end
end
