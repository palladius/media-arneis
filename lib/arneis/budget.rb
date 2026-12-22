# frozen_string_literal: true

# Arneis::Budget - worst-case $ estimate for a wizard project:
#   video     = scenes x max_rounds x Pricing::COST_PER_VEO_GEN
#   keyframes = scenes x max_rounds x Pricing::COST_PER_IMAGEN_GEN (only with a cast: Nano Banana keyframes)
#   music     = Pricing::COST_PER_LYRIA_GEN (once)
# first_pass_usd is the cost if every scene is accepted at round 1.

require_relative "constants"

module Arneis
  module Budget
    DEFAULT_SCENES = 4
    DEFAULT_ROUNDS = 10

    module_function

    def estimate(scenes:, max_rounds_per_scene:, cast: [], music: true)
      scenes = [scenes.to_i, 0].max
      rounds = [max_rounds_per_scene.to_i, 1].max
      kf_unit = Array(cast).empty? ? 0.0 : Pricing::COST_PER_IMAGEN_GEN
      music_usd = music ? Pricing::COST_PER_LYRIA_GEN : 0.0
      video = scenes * rounds * Pricing::COST_PER_VEO_GEN
      keyframes = scenes * rounds * kf_unit
      {
        scenes: scenes,
        max_rounds_per_scene: rounds,
        video_usd: video.round(2),
        keyframes_usd: keyframes.round(2),
        music_usd: music_usd.round(2),
        first_pass_usd: (scenes * (Pricing::COST_PER_VEO_GEN + kf_unit) + music_usd).round(2),
        max_total_usd: (video + keyframes + music_usd).round(2)
      }
    end

    # Music counts unless the draft explicitly has an empty background_music.
    def for_draft(draft)
      d = draft || {}
      bm = d["background_music"]
      music = !d.key?("background_music") || !(bm.is_a?(Hash) ? bm["prompt"] : bm).to_s.strip.empty?
      estimate(
        scenes: d["scenes"] || DEFAULT_SCENES,
        max_rounds_per_scene: d.dig("budget", "max_rounds_per_scene") || DEFAULT_ROUNDS,
        cast: Array(d["cast"]),
        music: music
      )
    end
  end
end
