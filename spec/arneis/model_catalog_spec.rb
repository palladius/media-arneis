require "spec_helper"
require "date"
require "arneis"

RSpec.describe Arneis::ModelCatalog do
  it "parses etc/models.yaml with a valid updated_at and all kinds" do
    expect(described_class.updated_at).to be_a(Date)
    Arneis::ModelCatalog::KINDS.each do |kind|
      models = described_class.models(kind)
      expect(models).not_to be_empty, "kind #{kind} has no models"
      default = described_class.default_id(kind)
      expect(models.map { |m| m["id"] }).to include(default), "default #{default} missing from #{kind} list"
      models.each do |m|
        expect(m["id"]).to be_a(String)
        expect(m["label"]).to be_a(String)
        expect(m["region"]).to be_a(String), "#{m["id"]} needs a Vertex region"
      end
    end
  end

  it "never defaults to a deprecated or unsupported model" do
    %w[veo-2.0-generate-001 veo-3.0-generate-001 gemini-2.5-flash gemini-2.5-pro].each do |dead|
      Arneis::ModelCatalog::KINDS.each { |k| expect(described_class.default_id(k)).not_to eq(dead) }
    end
    Arneis::ModelCatalog::KINDS.each do |k|
      expect(described_class.supported?(k, described_class.default_id(k))).to be(true)
    end
  end

  it "computes staleness against max_age_days" do
    fresh_day = described_class.updated_at + 1
    stale_day = described_class.updated_at + described_class.max_age_days + 1
    expect(described_class.stale?(fresh_day)).to be(false)
    expect(described_class.stale?(stale_day)).to be(true)
    expect(described_class.staleness_warning(stale_day)).to include("etc/models.yaml")
  end

  it "WARNS (without failing) when the catalog is older than max_age_days" do
    if described_class.stale?
      warning = described_class.staleness_warning
      warn "\n#{"=" * 80}\n#{warning}\n#{"=" * 80}\n"
      RSpec.configuration.reporter.message(warning)
    end
    expect(described_class.age_days).to be >= 0
  end
end
