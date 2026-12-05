require "rails_helper"

RSpec.describe Repositories::Synchronizer do
  let(:now) { Time.zone.parse("2026-12-05 12:00:00 UTC") }
  let(:repository) { create(:repository, full_name: "acme/widgets", sync_status: "idle") }
  let(:client) { FakeGithubClient.new }

  it "persists a complete snapshot and normalized rows" do
    result = described_class.new(repository, client: client, now: now).call

    expect(result).to be_a(described_class::Result)
    expect(result.warnings).to eq([])
    expect(repository.reload).to be_sync_completed
    expect(repository.synced_at).to be_present
    expect(repository.snapshots.count).to eq(1)

    snapshot = repository.latest_snapshot
    expect(snapshot.captured_at).to be_within(1.second).of(now)
    expect(snapshot.commit_sha).to eq("b" * 40)
    expect(snapshot.payload.dig("counts", "commits_last_90_days")).to eq(2)
    expect(snapshot.payload.dig("tree", "test_file_count")).to eq(1)
    expect(snapshot.payload.dig("documentation", "readme", "has_installation_instructions")).to be(true)
    expect(snapshot.payload.dig("workflows", "test_commands")).to include("bundle exec rspec")
    expect(snapshot.payload.dig("testing", "framework")).to eq("RSpec")

    expect(repository.commits.count).to eq(2)
    expect(repository.releases.count).to eq(1)
    expect(repository.pull_requests.count).to eq(1)
    expect(repository.workflow_runs.count).to eq(2)
    expect(repository.metrics.count).to be > 0
    expect(repository.snapshots.count).to eq(1)
  end

  it "is idempotent across repeated syncs" do
    2.times { described_class.new(repository, client: client, now: now).call }

    expect(repository.commits.count).to eq(2)
    expect(repository.releases.count).to eq(1)
    expect(repository.workflow_runs.count).to eq(2)
    expect(repository.snapshots.count).to eq(2)
    expect(repository.commits.pluck(:sha).uniq.size).to eq(2)
  end

  it "marks the repository failed and preserves a readable error when GitHub fails" do
    failing = FakeGithubClient.new(repository_error: Github::Client::NotFound.new("missing"))

    expect {
      described_class.new(repository, client: failing, now: now).call
    }.to raise_error(Github::Client::NotFound)

    expect(repository.reload).to be_sync_failed
    expect(repository.sync_error).to eq("missing")
  end

  it "continues with an explicit availability warning when the tree is unavailable" do
    failing_tree = FakeGithubClient.new(tree_error: Github::Client::Forbidden.new("tree forbidden"))
    result = described_class.new(repository, client: failing_tree, now: now).call

    snapshot = repository.reload.latest_snapshot
    expect(result.warnings.join(" ")).to include("Tree unavailable")
    expect(snapshot.availability["tree"]).to be(false)
    expect(snapshot.payload.dig("documentation", "readme", "present")).to be(false)
  end

  it "does not treat an absent README as a successful readme check" do
    client.define_singleton_method(:tree) do |_full_name, ref:, recursive: true|
      { "entries" => [ { "path" => "Gemfile", "type" => "blob" } ], "truncated" => false }
    end

    described_class.new(repository, client: client, now: now).call
    snapshot = repository.latest_snapshot

    expect(snapshot.availability["readme"]).to be(false)
    expect(snapshot.payload.dig("documentation", "readme", "present")).to be(false)
    expect(snapshot.payload.dig("documentation", "gaps")).to include("No README found")
  end
end
