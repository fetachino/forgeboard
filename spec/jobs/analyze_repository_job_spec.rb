require "rails_helper"

RSpec.describe AnalyzeRepositoryJob do
  let(:repository) { create(:repository) }

  before do
    create(:repository_commit, repository: repository, committed_at: 2.days.ago)
    create(:release, repository: repository, published_at: 10.days.ago)
    create(:workflow_run, repository: repository, conclusion: "success", run_started_at: 1.day.ago)
  end

  it "creates a health assessment for the latest snapshot" do
    snapshot = create(:repository_snapshot, repository: repository)

    expect {
      described_class.perform_now(repository.id)
    }.to change(HealthAssessment, :count).by(1)

    assessment = HealthAssessment.find_by!(snapshot: snapshot)
    expect(assessment.overall_score).to be_between(0, 100)
    expect(repository.reload).to be_analysis_completed
  end

  it "is idempotent for the same snapshot" do
    create(:repository_snapshot, repository: repository)
    described_class.perform_now(repository.id)

    expect {
      described_class.perform_now(repository.id)
    }.not_to change(HealthAssessment, :count)
  end

  it "records a clear failure when no snapshot exists" do
    described_class.perform_now(repository.id)

    expect(repository.reload).to be_analysis_failed
    expect(repository.analysis_error).to match(/snapshot/i)
  end
end
