require "rails_helper"

RSpec.describe SecurityAudit::OsvClient do
  let(:base) { "https://api.osv.dev" }
  let(:client) { described_class.new }
  let(:package) do
    described_class::Package.new(ecosystem: "RubyGems", name: "nokogiri", version: "1.18.3-arm64-darwin",
                                 path: "Gemfile.lock")
  end

  def batch(queries, vulns_per_query)
    stub_request(:post, "#{base}/v1/querybatch")
      .with(body: hash_including("queries" => queries))
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                 body: { results: vulns_per_query.map { |ids| { vulns: ids.map { |id| { id: id } } } } }.to_json)
  end

  def details(id, severity: "HIGH")
    stub_request(:get, "#{base}/v1/vulns/#{id}")
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                 body: { id: id, summary: "Advisory #{id}", database_specific: { severity: severity }, aliases: [] }.to_json)
  end

  before do
    allow(Rails.cache).to receive(:read).and_return(nil)
    allow(Rails.cache).to receive(:write)
  end

  it "retries platform-specific gems under their versionless name" do
    exact = { "package" => { "name" => "nokogiri", "ecosystem" => "RubyGems" }, "version" => "1.18.3-arm64-darwin" }
    batch([ exact ], [ [] ])
    batch([ exact.merge("package" => { "name" => "nokogiri", "ecosystem" => "RubyGems" }) ], [ %w[GHSA-platform-1] ])
    details("GHSA-platform-1")

    result = client.query([ package ])

    expect(result.errors).to be_empty
    expect(result.vulnerabilities.size).to eq(1)
    expect(result.vulnerabilities.first).to include("id" => "GHSA-platform-1", "package" => "nokogiri",
                                                    "version" => "1.18.3-arm64-darwin", "severity" => "high")
  end

  it "reports one finding per advisory when several installed versions match" do
    rack = described_class::Package.new(ecosystem: "RubyGems", name: "rack", version: "3.0.0", path: "Gemfile.lock")
    rack_patch = described_class::Package.new(ecosystem: "RubyGems", name: "rack", version: "3.0.1", path: "Gemfile.lock")
    batch([ rack.query, rack_patch.query ], [ %w[GHSA-dup], %w[GHSA-dup] ])
    details("GHSA-dup")

    result = client.query([ rack, rack_patch ])

    expect(result.vulnerabilities.map { |item| item["id"] }).to eq([ "GHSA-dup" ])
  end

  it "does not call OSV for an empty package set" do
    result = client.query([])

    expect(result.queried).to eq(0)
    expect(result.vulnerabilities).to eq([])
  end
end
