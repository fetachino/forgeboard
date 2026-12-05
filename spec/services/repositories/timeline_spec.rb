require "rails_helper"

RSpec.describe Repositories::Timeline do
  let(:repository) { create(:repository) }

  before do
    create(:repository_commit, repository: repository, message: "Commit message", committed_at: 2.days.ago)
    create(:release, repository: repository, tag_name: "v2.0.0", published_at: 1.day.ago)
    create(:pull_request, repository: repository, title: "PR title", github_updated_at: 3.hours.ago)
    create(:workflow_run, repository: repository, name: "CI", conclusion: "success", run_started_at: 2.hours.ago, status: "completed")
    run = create(:verification_run, repository: repository, finished_at: 1.hour.ago)
    create(:verification_step, verification_run: run, kind: "inspection", status: "passed")
    create(:webhook_event, repository: repository, received_at: 30.minutes.ago, status: "processed")
  end

  it "combines evidence sources into one reverse-chronological stream" do
    events = described_class.new(repository).call

    expect(events.map(&:kind)).to eq(%w[webhook verification workflow_run pull_request release commit])
    expect(events.map(&:occurred_at)).to eq(events.map(&:occurred_at).sort.reverse)
  end

  it "keeps provenance attached to every event" do
    events = described_class.new(repository).call

    expect(events.map(&:provenance).uniq).to contain_exactly("github", "verification")
    expect(events.find { |event| event.kind == "release" }.title).to eq("Released v2.0.0")
  end

  it "honors the limit" do
    expect(described_class.new(repository, limit: 2).call.size).to eq(2)
  end
end
