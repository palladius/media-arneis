# frozen_string_literal: true

# Arneis::AvRater - Ruby wrapper around util/av_rater.py (multimodal audio+video autorater, strict JSON on stdout)
# plus persistence of results into the project's .state.yaml:
#   scenes[i].rating = {video_quality, audio_quality, overall, likeness, issues, suggested_feedback, transcript, model, rated_at}
#   rating          = {total, rated_at, montage}

require "json"
require "open3"
require "yaml"
require "time"

module Arneis
  class AvRater
    class Error < StandardError; end

    REPO_ROOT = File.expand_path("../..", __dir__)
    SCRIPT = File.join(REPO_ROOT, "util", "av_rater.py")
    DEFAULT_TIMEOUT_SEC = 420
    PROJECT_TIMEOUT_SEC = 1800
    RATING_KEYS = %w[video_quality audio_quality overall likeness issues suggested_feedback transcript model rated_at].freeze
    STATE_LOCK = Mutex.new

    attr_reader :timeout

    # runner: ->(argv, timeout) { [stdout, stderr, success_bool] } (injected in specs; default shells out via uv).
    def initialize(runner: nil, script: SCRIPT, timeout: DEFAULT_TIMEOUT_SEC)
      @runner = runner || method(:default_runner)
      @script = script
      @timeout = timeout
    end

    def self.autorate_enabled?
      ENV.fetch("ARNEIS_AUTORATE", "true") == "true"
    end

    # One clip -> normalized rating hash (string keys).
    def rate_clip(video:, scene_text:, language: nil, refs: nil, keyframe: nil)
      args = ["clip", "--video", video.to_s, "--scene-text", scene_text.to_s]
      args += ["--language", language.to_s] if language
      args += ["--refs", refs.to_s] if refs
      args += ["--keyframe", keyframe.to_s] if keyframe && File.exist?(keyframe.to_s)
      self.class.normalize_clip(run_json(args, @timeout))
    end

    # Whole output dir -> {"clips" => [...], "montage" => {...}|nil, "total" => Float|nil, ...}.
    def rate_project(dir, montage: true)
      args = ["project", "--dir", dir.to_s]
      args << "--no-montage" unless montage
      data = run_json(args, [@timeout, PROJECT_TIMEOUT_SEC].max)
      data["clips"] = Array(data["clips"]).map { |c| c.merge(self.class.normalize_clip(c)) }
      data["montage"] = data["montage"].merge(self.class.normalize_clip(data["montage"])) if data["montage"].is_a?(Hash)
      data["total"] = self.class.score(data["total"])
      data
    end

    # Rates scene N of an output dir (reads description/keyframe from .state.yaml) and persists it.
    def rate_scene!(dir, scene_num)
      state = self.class.load_state(dir)
      scene = Array(state["scenes"]).find { |s| s["scene"].to_i == scene_num.to_i }
      raise Error, "scene #{scene_num} not found in #{dir}" unless scene

      video = File.join(dir, "video", "scene_#{scene_num}", "video.mp4")
      raise Error, "no video for scene #{scene_num}" unless File.exist?(video) && !File.exist?("#{video}.mock")

      kf = scene["keyframe"] ? File.join(dir, scene["keyframe"]) : nil
      rating = rate_clip(video: video, scene_text: scene["description"], keyframe: kf)
      self.class.persist_clip!(dir, scene_num, rating)
      self.class.refresh_total!(dir)
      rating
    end

    # Rates every clip + montage and persists everything. Returns the raw project result.
    def rate_project!(dir)
      res = rate_project(dir)
      self.class.persist_project!(dir, res)
      res
    end

    # ---------------------------------------------------------------- persistence (class-level, thread-safe)

    def self.state_file(dir) = File.join(File.expand_path(dir), ".state.yaml")

    def self.load_state(dir)
      YAML.load_file(state_file(dir)) || {}
    end

    # Read-modify-write of .state.yaml under an in-process mutex + advisory file lock.
    def self.with_state(dir)
      STATE_LOCK.synchronize do
        File.open("#{state_file(dir)}.lock", File::RDWR | File::CREAT, 0o644) do |lock|
          lock.flock(File::LOCK_EX)
          state = load_state(dir)
          result = yield state
          File.write(state_file(dir), state.to_yaml)
          result
        end
      end
    end

    def self.persist_clip!(dir, scene_num, rating)
      with_state(dir) do |state|
        scene = Array(state["scenes"]).find { |s| s["scene"].to_i == scene_num.to_i }
        scene["rating"] = rating.slice(*RATING_KEYS) if scene
        !!scene
      end
    end

    def self.persist_project!(dir, res)
      with_state(dir) do |state|
        Array(res["clips"]).each do |c|
          next if c["error"]

          scene = Array(state["scenes"]).find { |s| s["scene"].to_i == c["scene"].to_i }
          scene["rating"] = normalize_clip(c).slice(*RATING_KEYS) if scene
        end
        montage = (res["montage"].is_a?(Hash) && !res["montage"]["error"]) ? normalize_clip(res["montage"]).slice(*RATING_KEYS) : nil
        state["rating"] = {"total" => score(res["total"]), "rated_at" => res["rated_at"] || Time.now.utc.iso8601,
                           "montage" => montage}.compact
      end
    end

    # Recomputes the project total from persisted clip ratings (+ montage rating, if any).
    def self.refresh_total!(dir)
      with_state(dir) do |state|
        scores = Array(state["scenes"]).filter_map { |s| s.dig("rating", "overall") }
        prev = state["rating"].is_a?(Hash) ? state["rating"] : {}
        state["rating"] = prev.merge("total" => total(scores, prev.dig("montage", "overall")), "rated_at" => Time.now.utc.iso8601)
        state["rating"]["total"]
      end
    end

    # Same formula as util/av_rater.py: 0.7*mean + 0.3*min, blended 75/25 with the montage overall.
    def self.total(clip_scores, montage_score = nil)
      scores = clip_scores.compact.map(&:to_f)
      return score(montage_score) if scores.empty?

      t = 0.7 * (scores.sum / scores.size) + 0.3 * scores.min
      t = 0.75 * t + 0.25 * montage_score.to_f if montage_score
      score(t)
    end

    def self.score(x)
      return nil if x.nil?

      Float(x).clamp(0.0, 10.0).round(1)
    rescue ArgumentError, TypeError
      nil
    end

    def self.normalize_clip(data)
      raise Error, "rater returned no JSON object" unless data.is_a?(Hash)

      tr = data["transcript"]
      tr = {"language" => "unknown", "text" => tr.to_s} unless tr.is_a?(Hash)
      {
        "video_quality" => score(data["video_quality"]),
        "audio_quality" => score(data["audio_quality"]),
        "overall" => score(data["overall"]),
        "likeness" => score(data["likeness"]),
        "issues" => Array(data["issues"]).select { |i| i.is_a?(Hash) },
        "suggested_feedback" => data["suggested_feedback"].to_s.strip,
        "transcript" => tr,
        "model" => data["model"],
        "rated_at" => data["rated_at"] || Time.now.utc.iso8601
      }
    end

    private

    def run_json(args, timeout)
      out, err, ok = @runner.call(command(args), timeout)
      raise Error, "av_rater.py #{args.first} failed: #{err.to_s.strip[-500..] || err}" unless ok

      start = out.to_s.index("{")
      raise Error, "av_rater.py returned no JSON (stderr: #{err.to_s.strip[-200..]})" unless start

      JSON.parse(out[start..])
    rescue JSON::ParserError => e
      raise Error, "av_rater.py returned invalid JSON: #{e.message}"
    end

    def command(args)
      ["uv", "run", "--quiet", @script, *args]
    end

    def default_runner(argv, timeout)
      env = {"UV_INDEX_URL" => ENV.fetch("UV_INDEX_URL", "https://pypi.org/simple")}
      out, err, status = Open3.capture3(env, "timeout", timeout.to_i.to_s, *argv, chdir: REPO_ROOT)
      err += "\n(timed out after #{timeout}s)" if status.exitstatus == 124
      [out, err, status.success?]
    end
  end
end
