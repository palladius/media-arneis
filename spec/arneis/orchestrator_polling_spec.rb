require "spec_helper"
require "arneis"

RSpec.describe "Arneis::Orchestrator polling and verification" do
  it "completes async polling tasks without triggering false deadlock and runs verification" do
    polls = 0
    verified = false

    allow(Arneis::Validator).to receive(:verify_assets) do |_task|
      verified = true
      {success: true, message: "OK"}
    end

    orchestrator = Arneis::Orchestrator.new(async: true, verify: true, eval: false)
    downstream_ran = false

    orchestrator.add_task(
      :scene_1,
      outputs: {"/tmp/fake_scene_1.mp4" => :video},
      check_status_block: lambda do
        polls += 1
        (polls >= 2) ? {status: "done"} : {status: "polling"}
      end
    ) do
      {status: "polling", operation_id: "op-123"}
    end

    orchestrator.add_task(:montage, dependencies: [:scene_1]) do
      downstream_ran = true
      {status: "done"}
    end

    orchestrator.run

    expect(polls).to eq(2)
    expect(verified).to be(true)
    expect(downstream_ran).to be(true)
    expect(orchestrator.completed_tasks).to include(:scene_1, :montage)
  end
end
