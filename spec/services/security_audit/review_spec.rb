require "rails_helper"

RSpec.describe SecurityAudit::Review do
  let(:tree) do
    {
      "community" => { "security" => "SECURITY.md" },
      "dependabot" => ".github/dependabot.yml",
      "renovate" => nil,
      "lockfiles" => [ "Gemfile.lock" ]
    }
  end
  let(:file_texts) { { "Gemfile.lock" => "GEM\n  specs:\n    rack (3.2.1)\n" } }
  let(:osv_result) do
    SecurityAudit::OsvClient::Result.new(
      vulnerabilities: [
        {
          "id" => "GHSA-test",
          "summary" => "A test advisory",
          "severity" => "high",
          "package" => "rack",
          "ecosystem" => "RubyGems",
          "version" => "3.2.1",
          "manifest" => "Gemfile.lock",
          "url" => "https://osv.dev/vulnerability/GHSA-test",
          "aliases" => []
        }
      ],
      queried: 1,
      errors: [],
      cached: false
    )
  end
  let(:osv) { instance_double(SecurityAudit::OsvClient, query: osv_result) }

  it "turns a public advisory into an evidence-backed attention state" do
    review = described_class.new(tree: tree, file_texts: file_texts, osv_client: osv).call

    expect(review["status"]).to eq("attention")
    expect(review["score"]).to be < 100
    expect(review["severity_counts"]["high"]).to eq(1)
    expect(review["vulnerabilities"].first["id"]).to eq("GHSA-test")
    expect(review.dig("vulnerability_alerts", "visible")).to be(false)
  end

  it "names GitHub alert visibility as supplemental rather than a scoring input" do
    review = described_class.new(tree: tree, file_texts: file_texts, osv_client: osv).call
    alert_check = review["checks"].find { |check| check["key"] == "github_alerts" }

    expect(alert_check["weight"]).to eq(0)
    expect(alert_check["role"]).to eq("supplemental")
    expect(review.dig("vulnerability_alerts", "supplemental")).to be(true)
  end

  it "does not invent a score when no lockfile can be parsed" do
    review = described_class.new(tree: tree, file_texts: {}, osv_client: osv).call

    expect(review["score"]).to be_nil
    expect(review["status"]).to eq("partial")
    expect(review["checks"].find { |check| check["key"] == "dependency_advisories" }["status"]).to eq("unavailable")
  end

  it "flags broad workflow permissions and tag-pinned actions" do
    workflows = [
      { "path" => ".github/workflows/ci.yml", "content" => <<~YAML }
        name: CI
        on: push
        permissions: write-all
        jobs:
          test:
            runs-on: ubuntu-latest
            steps:
              - uses: actions/checkout@v4
      YAML
    ]

    review = described_class.new(tree: tree, file_texts: file_texts, workflows: workflows, osv_client: osv).call
    workflow = review["workflow"]

    expect(workflow["broad_permissions"]).to include(".github/workflows/ci.yml")
    expect(workflow["unpinned_actions"]).to eq(1)
    expect(workflow["status"]).to eq("failed")
  end
end
