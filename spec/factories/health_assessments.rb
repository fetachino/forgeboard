FactoryBot.define do
  factory :health_assessment do
    repository
    snapshot { association :repository_snapshot, repository: repository }
    overall_score { 78 }
    grade { "C" }
    status { "solid" }
    confidence { "high" }
    coverage { 100 }
    methodology_version { Health::Methodology::VERSION }
    verified { false }
    computed_at { Time.current }
    categories do
      Health::Methodology::CATEGORIES.map do |definition|
        {
          "key" => definition[:key],
          "label" => definition[:label],
          "weight" => definition[:weight],
          "score" => 78,
          "status" => "fair",
          "summary" => "Test evidence for #{definition[:label]}.",
          "availability" => "available",
          "verified" => false,
          "evidence" => [],
          "signals" => {},
          "observed_at" => Time.current.utc.iso8601
        }
      end
    end
  end
end
