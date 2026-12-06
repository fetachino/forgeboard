module Health
  # The scoring contract. Weights sum to 100; when a category cannot be
  # measured its weight is removed and the remaining weights are renormalized,
  # which is why coverage and confidence are reported alongside the score.
  module Methodology
    VERSION = "1.1.0"

    CATEGORIES = [
      {
        key: "maintenance",
        label: "Maintenance activity",
        weight: 20,
        description: "How recently and how regularly the default branch changes, and whether the project is still pushed to.",
        inputs: [ "Default-branch commit history", "Latest push timestamp", "Archived flag" ],
        limits: [ "Commit cadence is computed from the most recent 40 commits GitHub returns, not the full history." ]
      },
      {
        key: "ci",
        label: "CI reliability",
        weight: 20,
        description: "The outcome of recent GitHub Actions runs, with an emphasis on runs that actually succeeded or failed.",
        inputs: [ "Completed workflow runs", "Conclusions", "Workflow definitions" ],
        limits: [ "Skipped, cancelled and neutral runs are excluded from the success rate." ]
      },
      {
        key: "releases",
        label: "Release consistency",
        weight: 10,
        description: "Whether the project publishes releases, how recently, how often, and whether tags look semantic.",
        inputs: [ "Published GitHub releases", "Release timestamps", "Tag names" ],
        limits: [ "Draft releases are excluded. Releases created outside GitHub's releases feature may be invisible." ]
      },
      {
        key: "documentation",
        label: "Documentation",
        weight: 15,
        description: "README substance, installation and usage guidance, and the community files that make a project usable.",
        inputs: [ "README content", "Community files", "docs/ directory" ],
        limits: [ "README character and heading counts are proxies for substance, not a judgement of writing quality." ]
      },
      {
        key: "testing",
        label: "Test and build evidence",
        weight: 15,
        description: "Evidence that tests exist and are wired into CI, plus whether an isolated verification run has executed them.",
        inputs: [ "Test file paths", "Test configuration", "CI test commands", "Verification runs" ],
        limits: [ "Detected tests are not the same as passing tests. Only an isolated execution is treated as verification." ]
      },
      {
        key: "dependencies",
        label: "Dependency maintenance",
        weight: 10,
        description: "Pinned dependency versions and automation that keeps dependencies current.",
        inputs: [ "Manifests and lockfiles", "Dependabot or Renovate configuration", "Public OSV advisory scan", "Vulnerability alert availability" ],
        limits: [
          "Public advisories are matched by ecosystem, package and version; this is not a proof that the dependency graph is safe.",
          "GitHub vulnerability alerts are supplemental and depend on repository permission; the public OSV scan does not."
        ]
      },
      {
        key: "reproducibility",
        label: "Reproducibility",
        weight: 10,
        description: "Whether a container definition, pinned dependencies, installation instructions, CI and a test command make the project rebuildable.",
        inputs: [ "Dockerfile / Compose", "Lockfiles", "README installation steps", "CI workflow", "Detected test command", "Isolated verification" ],
        limits: [ "Inspection-only evidence is capped at 60. A verified build/test execution is required for a higher score." ]
      }
    ].freeze

    TOTAL_WEIGHT = CATEGORIES.sum { |category| category[:weight] }
    STATUSES = {
      "healthy" => { label: "Healthy", tone: "positive", description: "The available evidence is consistently strong." },
      "solid" => { label: "Solid", tone: "positive", description: "Most signals are healthy, with identifiable gaps." },
      "needs_attention" => { label: "Needs attention", tone: "warning", description: "Material gaps exist in the available evidence." },
      "at_risk" => { label: "At risk", tone: "negative", description: "The available evidence is weak across several categories." },
      "insufficient_evidence" => { label: "Insufficient evidence", tone: "neutral", description: "Too little of the methodology could be measured to make a confident call." },
      "unavailable" => { label: "Unavailable", tone: "neutral", description: "No category could be measured from the collected data." }
    }.freeze
    CONFIDENCE = {
      "high" => { label: "High", minimum: 85, description: "At least 85% of the methodology's weight was measurable." },
      "medium" => { label: "Medium", minimum: 65, description: "65–84% of the methodology's weight was measurable." },
      "low" => { label: "Low", minimum: 40, description: "40–64% of the methodology's weight was measurable." },
      "none" => { label: "None", minimum: 0, description: "Less than 40% of the methodology's weight was measurable." }
    }.freeze

    module_function

    def category(key)
      CATEGORIES.find { |category| category[:key] == key.to_s }
    end

    def status_for(score)
      return "unavailable" if score.nil?
      return "healthy" if score >= 85
      return "solid" if score >= 70
      return "needs_attention" if score >= 55

      "at_risk"
    end

    def status_meta(status)
      STATUSES.fetch(status.to_s, STATUSES["unavailable"])
    end

    def grade_for(score)
      return "N/A" if score.nil?
      return "A" if score >= 90
      return "B" if score >= 80
      return "C" if score >= 70
      return "D" if score >= 60

      "F"
    end

    def confidence_for(coverage)
      return "high" if coverage >= 85
      return "medium" if coverage >= 65
      return "low" if coverage >= 40

      "none"
    end

    def confidence_label(code)
      CONFIDENCE.fetch(code.to_s, CONFIDENCE["none"])[:label]
    end

    def category_status(score)
      return "unavailable" if score.nil?
      return "strong" if score >= 80
      return "fair" if score >= 60

      "weak"
    end
  end
end
