# Arneis::Constants - Centralized model names and other project-wide constants.
# Defaults come from etc/models.yaml (Arneis::ModelCatalog); ENV vars still override.

require_relative "model_catalog"

module Arneis
  module Models
    # Resolution: ENV override > etc/models.yaml default > hardcoded fallback.
    GEMINI_FLASH = ENV["ARNEIS_FLASH_MODEL"] || ModelCatalog.default_id(:text, "gemini-4-hydrogen")
    GEMINI_PRO = ENV["ARNEIS_PRO_MODEL"] || "gemini-4-neon"

    # Generic main model
    MAIN = ENV["ARNEIS_MAIN_MODEL"] || GEMINI_FLASH

    # Gemini 4 thinking level for text/eval calls: low | medium | high | xhigh (empty string disables)
    THINKING_LEVEL = ENV.fetch("ARNEIS_THINKING_LEVEL", "medium")

    # Veo Video Generation (Veo 2/3.0 deprecated 2026-06-30 -> 404 on Vertex)
    VEO_2 = ENV["ARNEIS_VEO_2_MODEL"] || "veo-3.1-fast-generate-001"
    VEO_DEFAULT = ENV["ARNEIS_VEO_DEFAULT_MODEL"] || ModelCatalog.default_id(:video, "veo-3.1-fast-generate-001")

    # Lyria Music Generation (served from the Vertex 'global' location)
    LYRIA_CLIP = ENV["ARNEIS_LYRIA_CLIP_MODEL"] || ModelCatalog.default_id(:music, "lyria-3-clip-preview")
    LYRIA_DEFAULT = ENV["ARNEIS_LYRIA_DEFAULT_MODEL"] || "lyria-3-pro-preview"

    # Chirp Speech / Narration
    CHIRP_2 = ENV["ARNEIS_CHIRP_2_MODEL"] || "chirp_2"
    CHIRP_DEFAULT = ENV["ARNEIS_CHIRP_DEFAULT_MODEL"] || "chirp_3"

    # Nano Banana (image gen/edit with up to 14 reference images for character consistency)
    IMAGEN_DEFAULT = ENV["ARNEIS_IMAGEN_MODEL"] || ModelCatalog.default_id(:image, "gemini-nano-banana-2.1")
  end

  # Resource Pricing (Rough estimates)
  module Pricing
    COST_PER_VEO_GEN = 4.00
    COST_PER_LYRIA_GEN = 0.10
    COST_PER_IMAGEN_GEN = 0.05
    COST_PER_1K_TOKENS = 0.01
  end
end
