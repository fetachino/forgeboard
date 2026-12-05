require "rails_helper"

RSpec.describe Reproducibility::Inspector do
  let(:snapshot) { create(:repository_snapshot) }

  it "scores structural evidence out of ninety points" do
    result = described_class.new(snapshot).call

    expect(result.checks.size).to eq(6)
    expect(result.summary["base_score"]).to eq(90)
    expect(result.summary["max_score"]).to eq(90)
    expect(result.summary["passed"]).to eq(6)
    expect(result.checks.map(&:key)).to include("container_definition", "lockfile", "test_command")
  end

  it "reports missing container definitions and lockfiles as failures" do
    incomplete = create(:repository_snapshot, payload: SpecPayloads.complete(
      "tree" => { "docker_paths" => [], "lockfiles" => [], "manifests" => [ "Gemfile" ], "test_file_count" => 0,
                  "test_files" => [], "test_config_paths" => [], "workflow_paths" => [] },
      "testing" => { "detected_test_command" => nil, "test_file_count" => 0 },
      "workflows" => { "configured" => 0 },
      "documentation" => { "readme" => { "present" => false } }
    ))
    result = described_class.new(incomplete).call

    expect(result.checks.find { |check| check.key == "container_definition" }).to be_failed
    expect(result.checks.find { |check| check.key == "lockfile" }).to be_failed
    expect(result.summary["failed"]).to be >= 4
  end

  it "distinguishes a compose-only definition from a Dockerfile" do
    compose = create(:repository_snapshot, payload: SpecPayloads.complete(
      "tree" => SpecPayloads.complete["tree"].merge("docker_paths" => [ "docker-compose.yml" ])
    ))
    check = described_class.new(compose).call.checks.find { |entry| entry.key == "container_definition" }

    expect(check).to be_warning
    expect(check.points).to eq(5)
  end
end
