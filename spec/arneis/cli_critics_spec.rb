require "spec_helper"
require "tmpdir"
require "arneis"
require "arneis/critic_loop"

RSpec.describe Arneis::Cli, "critics" do
  it "runs CriticLoop with --max-rounds/--generate and exits 0 when all clips are accepted" do
    Dir.mktmpdir("arneis_cli_critics") do |dir|
      File.write(File.join(dir, ".state.yaml"), {"scenes" => []}.to_yaml)
      loop_double = instance_double(Arneis::CriticLoop, run: {"status" => "accepted"})
      expect(Arneis::CriticLoop).to receive(:new).with(dir, max_rounds: 3, generate: true).and_return(loop_double)
      expect { described_class.start(["critics", dir, "--max-rounds", "3", "--generate"]) }
        .to raise_error(SystemExit) { |e| expect(e.status).to eq(0) }
    end
  end

  it "exits 2 when the budget is exhausted and 1 for a non-project folder" do
    Dir.mktmpdir("arneis_cli_critics") do |dir|
      File.write(File.join(dir, ".state.yaml"), {"scenes" => []}.to_yaml)
      allow(Arneis::CriticLoop).to receive(:new).and_return(instance_double(Arneis::CriticLoop, run: {"status" => "budget_exhausted"}))
      expect { described_class.start(["critics", dir]) }.to raise_error(SystemExit) { |e| expect(e.status).to eq(2) }
    end
    expect { described_class.start(["critics", "/nonexistent/arneis"]) }
      .to output(/not an Arneis project/).to_stdout.and raise_error(SystemExit) { |e| expect(e.status).to eq(1) }
  end
end
