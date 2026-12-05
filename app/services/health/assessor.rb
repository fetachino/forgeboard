module Health
  # Deterministic scoring entry point. Given the same snapshot and repository
  # verification history, it produces the same category evidence and score.
  class Assessor
    Result = Struct.new(
      :overall_score,
      :grade,
      :status,
      :confidence,
      :coverage,
      :categories,
      :verified,
      :methodology_version,
      :computed_at,
      keyword_init: true
    )

    CATEGORY_CLASSES = {
      "maintenance" => Categories::Maintenance,
      "ci" => Categories::Ci,
      "releases" => Categories::Releases,
      "documentation" => Categories::Documentation,
      "testing" => Categories::Testing,
      "dependencies" => Categories::Dependencies,
      "reproducibility" => Categories::Reproducibility
    }.freeze

    def initialize(repository:, snapshot:, now: Time.current)
      @repository = repository
      @snapshot = snapshot
      @now = now
    end

    def call
      categories = Methodology::CATEGORIES.map do |definition|
        CATEGORY_CLASSES.fetch(definition[:key])
          .new(repository: @repository, snapshot: @snapshot, now: @now)
          .call
      end

      available = categories.select { |category| !category["score"].nil? }
      coverage = available.sum { |category| category["weight"].to_i }

      if available.empty?
        overall = 0
        grade = "N/A"
        status = "unavailable"
        confidence = "none"
      else
        weighted = available.sum { |category| category["score"].to_i * category["weight"].to_i }
        overall = (weighted.to_f / coverage).round
        grade = Methodology.grade_for(overall)
        status = coverage < 40 ? "insufficient_evidence" : Methodology.status_for(overall)
        confidence = Methodology.confidence_for(coverage)
      end

      Result.new(
        overall_score: overall,
        grade: grade,
        status: status,
        confidence: confidence,
        coverage: coverage,
        categories: categories,
        verified: categories.any? { |category| category["verified"] == true },
        methodology_version: Methodology::VERSION,
        computed_at: @now
      )
    end
  end
end
