# Arneis::ModelCatalog - Loads etc/models.yaml (model defaults + Studio selector catalog) and checks freshness.

require "yaml"
require "date"

module Arneis
  module ModelCatalog
    PATH = File.expand_path("../../etc/models.yaml", __dir__)
    KINDS = %w[text video image music].freeze

    module_function

    def data
      @data ||= File.exist?(PATH) ? YAML.safe_load_file(PATH) : {}
    rescue => e
      warn "⚠️  [ModelCatalog] Failed to parse #{PATH}: #{e.message}"
      @data = {}
    end

    def reload!
      @data = nil
      data
    end

    def models(kind)
      Array(data.dig("kinds", kind.to_s, "models"))
    end

    def find(kind, id)
      models(kind).find { |m| m["id"] == id }
    end

    def default_id(kind, fallback = nil)
      data.dig("kinds", kind.to_s, "default") || fallback
    end

    def supported?(kind, id)
      entry = find(kind, id)
      entry ? entry.fetch("supported", true) != false : false
    end

    def region_for(kind, id, fallback = nil)
      find(kind, id)&.dig("region") || fallback
    end

    def updated_at
      Date.parse(data["updated_at"].to_s)
    rescue
      nil
    end

    def max_age_days
      (data["max_age_days"] || 30).to_i
    end

    def age_days(today = Date.today)
      d = updated_at
      d ? (today - d).to_i : nil
    end

    def stale?(today = Date.today)
      age = age_days(today)
      age.nil? || age > max_age_days
    end

    def staleness_warning(today = Date.today)
      return nil unless stale?(today)

      "⚠️  etc/models.yaml was last updated #{data["updated_at"] || "never"} (#{age_days(today) || "?"} days ago, max #{max_age_days}). " \
        "Check `gemini-models` + the gemini-model-selector skill and bump updated_at."
    end

    def to_api
      {
        updated_at: data["updated_at"],
        max_age_days: max_age_days,
        age_days: age_days,
        stale: stale?,
        kinds: KINDS.to_h { |k| [k, {default: default_id(k), models: models(k)}] }
      }
    end
  end
end
