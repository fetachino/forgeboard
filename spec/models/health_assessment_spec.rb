require "rails_helper"

RSpec.describe HealthAssessment, type: :model do
  it "summarizes measured and missing categories" do
    assessment = create(:health_assessment)
    assessment.categories = [
      { "key" => "maintenance", "label" => "Maintenance activity", "weight" => 20, "score" => 80 },
      { "key" => "ci", "label" => "CI reliability", "weight" => 20, "score" => nil }
    ]
    assessment.coverage = 20

    expect(assessment.available_categories.size).to eq(1)
    expect(assessment.unavailable_categories.size).to eq(1)
    expect(assessment.category_score("maintenance")).to eq(80)
    expect(assessment.summary).to include("1 of 2")
  end

  it "requires a unique snapshot" do
    snapshot = create(:repository_snapshot)
    create(:health_assessment, repository: snapshot.repository, snapshot: snapshot)
    duplicate = build(:health_assessment, repository: snapshot.repository, snapshot: snapshot)

    expect(duplicate).not_to be_valid
  end

  it "validates the score range" do
    expect(build(:health_assessment, overall_score: 101)).not_to be_valid
    expect(build(:health_assessment, overall_score: -1)).not_to be_valid
  end
end
