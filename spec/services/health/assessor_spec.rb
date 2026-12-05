require "rails_helper"

RSpec.describe Health::Assessor do
  let(:now) { Time.zone.parse("2026-12-05 12:00:00 UTC") }
  let(:repository) { create(:repository, full_name: "acme/widgets") }
  let(:snapshot) { create(:repository_snapshot, repository: repository, captured_at: now - 1.hour) }

  before do
    create(:repository_commit, repository: repository, committed_at: now - 2.days)
    create(:release, repository: repository, published_at: now - 10.days)
    create(:workflow_run, repository: repository, conclusion: "success", run_started_at: now - 1.day)
  end

  it "produces seven documented categories and a weighted score" do
    result = described_class.new(repository: repository, snapshot: snapshot, now: now).call

    expect(result.categories.size).to eq(7)
    expect(result.categories.map { |category| category["key"] }).to eq(
      %w[maintenance ci releases documentation testing dependencies reproducibility]
    )
    expect(result.overall_score).to be_between(0, 100)
    expect(result.coverage).to eq(100)
    expect(result.grade).to eq(Health::Methodology.grade_for(result.overall_score))
    expect(result.status).to eq(Health::Methodology.status_for(result.overall_score))
    expect(result.methodology_version).to eq(Health::Methodology::VERSION)
  end

  it "is deterministic for the same evidence and clock" do
    first = described_class.new(repository: repository, snapshot: snapshot, now: now).call
    second = described_class.new(repository: repository, snapshot: snapshot, now: now).call

    expect(first.overall_score).to eq(second.overall_score)
    expect(first.categories).to eq(second.categories)
  end

  it "renormalizes weights when a category is unavailable" do
    incomplete = create(:repository_snapshot, :incomplete, repository: repository, captured_at: now - 2.hours)
    result = described_class.new(repository: repository, snapshot: incomplete, now: now).call

    available = result.categories.select { |category| category["score"].present? }
    expected = (available.sum { |category| category["score"] * category["weight"] }.to_f / available.sum { |category| category["weight"] }).round

    expect(result.coverage).to be < 100
    expect(result.overall_score).to eq(expected)
    expect(result.confidence).to eq(Health::Methodology.confidence_for(result.coverage))
  end

  it "reports insufficient evidence below 40 percent coverage" do
    repository.commits.delete_all
    repository.releases.delete_all
    repository.workflow_runs.delete_all
    sparse = create(:repository_snapshot, repository: repository, captured_at: now - 3.hours,
      availability: {},
      payload: SpecPayloads.complete(
        "availability" => { "tree" => false, "commits" => false, "releases" => false, "pull_requests" => false,
                            "workflow_runs" => false, "workflows" => false, "readme" => false },
        "counts" => { "latest_commit_at" => nil, "commits_last_90_days" => 0 },
        "tree" => {},
        "documentation" => { "readme" => {} },
        "testing" => { "test_file_count" => 0 }
      ))
    result = described_class.new(repository: repository, snapshot: sparse, now: now).call

    expect(result.coverage).to be < 40
    expect(result.status).to eq("insufficient_evidence")
    expect(result.confidence).to eq("none")
  end

  it "marks a category verified only when isolated execution succeeded" do
    run = create(:verification_run, :verified, repository: repository, finished_at: now - 1.hour)
    create(:verification_step, verification_run: run, kind: "command", status: "passed", command: "bundle exec rspec")

    result = described_class.new(repository: repository, snapshot: snapshot, now: now).call
    testing = result.categories.find { |category| category["key"] == "testing" }

    expect(testing["verified"]).to be(true)
    expect(result.verified).to be(true)
  end
end
