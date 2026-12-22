# frozen_string_literal: true

# Arneis::Critics - Ruby adapter around util/critics.py (Jean-Luc plot critic, strict JSON on stdout).
# The Python script owns prompts/personas; this class only builds storyboards, shells out and maps the JSON contract.

require "json"
require "open3"
require "tempfile"

module Arneis
  class Critics
    class Error < StandardError; end

    REPO_ROOT = File.expand_path("../..", __dir__)
    SCRIPT = File.join(REPO_ROOT, "util", "critics.py")
    DEFAULT_TIMEOUT_SEC = 300
    PITCH_NOTE = "PITCH PRE-SCORE: this is a proposal, nothing is shot yet (no scene is locked canon). " \
      "Judge the idea, its rhythm and its filmability; ignore dimensions that do not apply to this occasion."

    attr_reader :timeout, :max_parallel

    # runner: ->(argv) { [stdout, stderr, success_bool] } (injected in specs; default shells out via uv).
    def initialize(runner: nil, script: SCRIPT, timeout: DEFAULT_TIMEOUT_SEC, max_parallel: 5)
      @runner = runner || method(:default_runner)
      @script = script
      @timeout = timeout
      @max_parallel = [max_parallel.to_i, 1].max
    end

    # Storyboard JSON for util/critics.py: {title, brief, scenes: [{scene, title, description}]}.
    def self.storyboard_from_card(card, theme: nil)
      c = card.transform_keys(&:to_sym)
      beats = Array(c[:beats]).map { |b| b.transform_keys(&:to_sym) }
      brief = [theme.to_s.strip.empty? ? nil : "Occasion: #{theme.to_s.strip}.", c[:logline].to_s.strip,
        c[:tone].to_s.strip.empty? ? nil : "Tone: #{c[:tone]}.", PITCH_NOTE].compact.reject(&:empty?).join(" ")
      {
        "title" => c[:title].to_s,
        "brief" => brief,
        "scenes" => beats.each_with_index.map do |b, i|
          line = b[:line].to_s.strip
          {"scene" => i + 1, "title" => b[:title].to_s,
           "description" => line.empty? ? b[:description].to_s : "#{b[:description]} Line: \"#{line}\""}
        end
      }
    end

    # Jean-Luc plot verdict for a storyboard hash: {score:, verdict:, per_scene:, rewrite_demands:, raw:}.
    def plot(storyboard)
      Tempfile.create(["arneis_storyboard_", ".json"]) do |f|
        f.write(JSON.generate(storyboard))
        f.flush
        out, err, ok = @runner.call(["plot", "--storyboard", f.path].then { |args| command(args) })
        raise Error, "critics.py plot failed: #{err.to_s.strip[-500..] || err}" unless ok

        data = extract_json(out)
        raise Error, "critics.py plot returned no JSON object (stderr: #{err.to_s.strip[-200..]})" unless data.is_a?(Hash)

        {
          score: clamp_score(data["overall"]),
          verdict: data["quote"].to_s,
          per_scene: Array(data["per_scene"]),
          rewrite_demands: Array(data["rewrite_demands"]),
          raw: data
        }
      end
    end

    # Per-clip critics (util/critics.py clip): critic is "mamma" (likeness vs Riccardo refs), "jeanluc" or "both".
    # Returns the raw JSON hash ({"mamma" => {...}, "jeanluc" => {...}}).
    def clip(video:, scene_text:, critic: "both", keyframe: nil)
      args = ["clip", "--video", video.to_s, "--scene-text", scene_text.to_s, "--critic", critic.to_s]
      args += ["--keyframe", keyframe.to_s] if keyframe && File.exist?(keyframe.to_s)
      out, err, ok = @runner.call(command(args))
      raise Error, "critics.py clip failed: #{err.to_s.strip[-500..] || err}" unless ok

      data = extract_json(out)
      raise Error, "critics.py clip returned no JSON object" unless data.is_a?(Hash)

      data
    end

    # Adds :jeanluc => {score, verdict} (or {score: nil, error:}) to each card; runs up to max_parallel at once.
    def prescore(cards, theme: nil)
      results = Array.new(cards.size)
      queue = Queue.new
      cards.each_with_index { |c, i| queue << [c, i] }
      workers = Array.new([max_parallel, cards.size].min) do
        Thread.new do
          loop do
            card, idx = begin
              queue.pop(true)
            rescue ThreadError
              break
            end
            results[idx] = card.merge(jeanluc: score_card(card, theme))
          end
        end
      end
      workers.each(&:join)
      results
    end

    private

    def score_card(card, theme)
      res = plot(self.class.storyboard_from_card(card, theme: theme))
      {score: res[:score], verdict: res[:verdict]}
    rescue => e
      {score: nil, verdict: nil, error: e.message[0, 300]}
    end

    def command(args)
      ["timeout", @timeout.to_s, "uv", "run", "--quiet", @script, *args]
    end

    def default_runner(argv)
      env = {"UV_INDEX_URL" => ENV["UV_INDEX_URL"] || "https://pypi.org/simple"}
      out, err, status = Open3.capture3(env, *argv, chdir: REPO_ROOT)
      [out, err, status.success?]
    rescue Errno::ENOENT => e
      ["", e.message, false]
    end

    def extract_json(text)
      t = text.to_s
      JSON.parse(t)
    rescue JSON::ParserError
      start = t.index("{")
      stop = t.rindex("}")
      return nil unless start && stop && stop > start

      begin
        JSON.parse(t[start..stop])
      rescue JSON::ParserError
        nil
      end
    end

    def clamp_score(v)
      return nil if v.nil?

      Float(v).clamp(0.0, 10.0)
    rescue ArgumentError, TypeError
      nil
    end
  end
end
