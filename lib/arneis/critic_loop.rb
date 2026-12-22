# frozen_string_literal: true

# Arneis::CriticLoop - `arnectl critics <dir> --max-rounds N [--generate]`.
# 1. Jean-Luc scores the storyboard (logged; v1 never rewrites the spec automatically).
# 2. Optionally generates (arnectl resume), then judges every clip: Mamma (likeness, only scenes where Riccardo
#    appears, since util/critics.py's Mamma persona and refs are Riccardo-specific) and, if enabled, the graphics critic
#    (Jean-Luc imagery). Failing clips get the critics' concrete fixes as feedback (trash + pending) and are
#    regenerated, up to max_rounds Veo takes per scene. Everything is logged to critics_log.json and state.

require "json"
require "yaml"
require "time"
require_relative "critics"

module Arneis
  class CriticLoop
    ARNECTL = File.expand_path("../../bin/arnectl", __dir__)
    LIKENESS_IDS = %w[riccardo].freeze
    DEFAULT_CFG = {
      "plot" => {"enabled" => true, "threshold" => 9},
      "likeness" => {"enabled" => true, "threshold" => 8.5},
      "graphics" => {"enabled" => false, "threshold" => 8}
    }.freeze

    def initialize(dir, max_rounds: 10, generate: false, critics: nil, resume: nil, feedback: nil, log: $stdout)
      @dir = File.expand_path(dir)
      @max_rounds = [max_rounds.to_i, 1].max
      @generate = generate
      @critics = critics || Critics.new
      @resume = resume || method(:default_resume)
      @feedback = feedback || method(:default_feedback)
      @log = log
    end

    def run
      state = load_state
      cfg = DEFAULT_CFG.merge(state["critics"].is_a?(Hash) ? state["critics"] : {}) { |_k, a, b| a.merge(b) }
      report = {"started_at" => Time.now.utc.iso8601, "max_rounds" => @max_rounds, "plot" => nil, "scenes" => {}}
      report["plot"] = plot_phase(state, cfg) if cfg.dig("plot", "enabled")

      round = 1
      loop do
        if @generate
          say "🎬 Round #{round}/#{@max_rounds}: generating (arnectl resume)"
          @resume.call(@dir)
        end
        state = load_state
        failing = judge_clips(state, cfg, report, round)
        break if failing.empty? || !@generate || round >= @max_rounds

        failing.each { |aid, fixes| @feedback.call(@dir, aid, feedback_prompt(fixes)) }
        round += 1
      end

      report["status"] = overall_status(report)
      report["finished_at"] = Time.now.utc.iso8601
      persist(report)
      say "🏁 Critics loop #{report["status"]}"
      report
    end

    private

    def plot_phase(state, cfg)
      threshold = cfg.dig("plot", "threshold").to_f
      res = @critics.plot(storyboard(state))
      say "🇫🇷 Jean-Luc plot: #{res[:score]} — #{res[:verdict]}"
      {"score" => res[:score], "verdict" => res[:verdict], "rewrite_demands" => res[:rewrite_demands],
       "threshold" => cfg.dig("plot", "threshold"), "passed" => !res[:score].nil? && res[:score] >= threshold}
    rescue => e
      {"error" => e.message[0, 300], "passed" => false, "threshold" => cfg.dig("plot", "threshold")}
    end

    # Returns {asset_id => [fixes]} for clips that are below threshold this round.
    def judge_clips(state, cfg, report, round)
      failing = {}
      Array(state["scenes"]).each do |scene|
        aid = "scene_#{scene["scene"]}"
        entry = (report["scenes"][aid] ||= {"rounds" => 0})
        next if entry["passed"] # accepted in an earlier round (or no critic applies)

        video = File.join(@dir, "video", "scene_#{scene["scene"]}", "video.mp4")
        # Nothing is ever accepted unjudged: a missing or mocked clip is "no_video", whatever the critics config.
        unless real_video?(video)
          entry.merge!("passed" => false, "status" => "no_video", "error" => "no video yet")
          say "  ⚪ #{aid}: no video yet"
          next
        end

        critic = critic_for(scene, state, cfg)
        if critic.nil? # real clip, but no critic applies (e.g. no Riccardo and graphics off)
          entry.merge!("passed" => true, "skipped" => true, "status" => "accepted", "error" => nil, "round_passed" => round)
          next
        end

        entry["rounds"] = round
        verdict = evaluate(video, scene, critic, cfg)
        entry.merge!(verdict.except(:fixes).transform_keys(&:to_s))
        entry["status"] = if entry["passed"]
          "accepted"
        else
          (entry["error"] ? "error" : "rejected")
        end
        if entry["passed"]
          entry["round_passed"] = round
        elsif entry["error"].nil?
          failing[aid] = verdict[:fixes]
        end
      end
      failing
    end

    # Precedence: no_video > budget_exhausted (clips rejected/errored) > plot_below_threshold > accepted.
    def overall_status(report)
      scenes = report["scenes"].values
      return "no_video" if scenes.empty? || scenes.any? { |x| x["status"] == "no_video" }
      return "budget_exhausted" unless scenes.all? { |x| x["passed"] }
      return "plot_below_threshold" if report["plot"] && !report["plot"]["passed"]

      "accepted"
    end

    def real_video?(path)
      File.file?(path) && File.size(path).positive? && !File.exist?("#{path}.mock")
    end

    def critic_for(scene, state, cfg)
      cast = scene.key?("characters") ? Array(scene["characters"]) : Array(state["characters"])
      mamma = cfg.dig("likeness", "enabled") && !(cast & LIKENESS_IDS).empty?
      graphics = cfg.dig("graphics", "enabled")
      return "both" if mamma && graphics
      return "mamma" if mamma
      return "jeanluc" if graphics

      nil
    end

    def evaluate(video, scene, critic, cfg)
      keyframe = scene["keyframe"] ? File.expand_path(scene["keyframe"].to_s, @dir) : nil
      res = @critics.clip(video: video, scene_text: scene["description"].to_s, critic: critic, keyframe: keyframe)
      mamma = res["mamma"].is_a?(Hash) ? res["mamma"] : nil
      jl = res["jeanluc"].is_a?(Hash) ? res["jeanluc"] : nil
      passed = true
      out = {}
      if mamma
        out[:likeness] = mamma["likeness"].to_f
        out[:mamma] = mamma["commento"].to_s
        passed &&= out[:likeness] >= cfg.dig("likeness", "threshold").to_f
      end
      if jl && cfg.dig("graphics", "enabled")
        out[:imagery] = jl["imagery"]
        out[:jeanluc] = jl["quote"].to_s
        passed &&= jl["imagery"].to_f >= cfg.dig("graphics", "threshold").to_f
      end
      say "  🎞️ #{File.basename(File.dirname(video))}: #{out.slice(:likeness, :imagery).map { |k, v| "#{k}=#{v}" }.join(" ")} #{passed ? "✅" : "❌"}"
      out.merge(passed: passed, error: nil, fixes: Array(mamma&.dig("correzioni")) + Array(jl&.dig("fixes")))
    rescue => e
      {passed: false, error: e.message[0, 300], fixes: []}
    end

    def feedback_prompt(fixes)
      fixes = Array(fixes).map(&:to_s).reject(&:empty?).first(4)
      fixes.empty? ? "Critics rejected this take: regenerate with a closer likeness and cleaner visuals." : "Critics: #{fixes.join("; ")}"
    end

    def storyboard(state)
      spec = load_spec
      w = state["wizard"].is_a?(Hash) ? state["wizard"] : {}
      {
        "title" => spec["project_title"] || state["project_title"].to_s,
        "brief" => [w["theme"], w["logline"], Critics::PITCH_NOTE.sub("PITCH PRE-SCORE: this is a proposal", "STORYBOARD REVIEW: this is the shooting script")].compact.reject(&:empty?).join(" "),
        "scenes" => Array(spec["scenes"] || state["scenes"]).map { |s| s.slice("scene", "title", "description") }
      }
    end

    def load_state
      YAML.load_file(File.join(@dir, ".state.yaml")) || {}
    end

    def load_spec
      yaml = Dir.glob(File.join(@dir, "*.yaml")).find { |f| (YAML.load_file(f) || {})["kind"] == "VideoProject" }
      yaml ? (YAML.load_file(yaml)["spec"] || {}) : {}
    rescue
      {}
    end

    def persist(report)
      clean = JSON.parse(JSON.generate(report))
      File.write(File.join(@dir, "critics_log.json"), JSON.pretty_generate(clean))
      state_file = File.join(@dir, ".state.yaml")
      state = load_state
      state["critics_log"] = clean
      File.write(state_file, state.to_yaml)
    end

    def default_resume(dir)
      system(RbConfig.ruby, ARNECTL, "resume", dir)
    end

    def default_feedback(dir, target, prompt)
      require_relative "cli" unless defined?(Arneis::Cli)
      cli = Arneis::Cli.new
      cli.options = {prompt: prompt, target: target, force: true}
      cli.feedback(dir)
    end

    def say(msg)
      @log.puts(msg)
    end
  end
end
