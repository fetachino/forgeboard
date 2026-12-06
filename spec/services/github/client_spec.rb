require "rails_helper"

RSpec.describe Github::Client do
  let(:client) { described_class.new(token: "test-token") }
  let(:base) { "https://api.github.com" }

  it "sends the API version and bearer token" do
    stub = stub_request(:get, "#{base}/repos/acme/widgets")
      .with(headers: { "Authorization" => "Bearer test-token", "X-GitHub-Api-Version" => "2022-11-28" })
      .to_return(status: 200, headers: { "Content-Type" => "application/json", "X-RateLimit-Remaining" => "4999" },
                 body: { full_name: "acme/widgets" }.to_json)

    expect(client.repository("acme/widgets")).to include("full_name" => "acme/widgets")
    expect(stub).to have_been_requested
    expect(client.rate_limit[:remaining]).to eq(4999)
  end

  it "does not let the separate search quota overwrite the core budget" do
    stub_request(:get, "#{base}/repos/acme/widgets")
      .to_return(status: 200, headers: { "Content-Type" => "application/json", "X-RateLimit-Remaining" => "4321",
                                         "X-RateLimit-Limit" => "5000", "X-RateLimit-Resource" => "core" },
                 body: { full_name: "acme/widgets" }.to_json)
    stub_request(:get, "#{base}/search/issues")
      .with(query: hash_including("q" => "repo:acme/widgets is:issue is:open"))
      .to_return(status: 200, headers: { "Content-Type" => "application/json", "X-RateLimit-Remaining" => "29",
                                         "X-RateLimit-Limit" => "30", "X-RateLimit-Resource" => "search" },
                 body: { total_count: 2 }.to_json)

    client.repository("acme/widgets")
    client.search_issue_count("acme/widgets")

    expect(client.rate_limit).to include(remaining: 4321, limit: 5000, resource: "core")
  end

  it "maps not found responses to NotFound" do
    stub_request(:get, "#{base}/repos/acme/missing").to_return(status: 404, body: { message: "Not Found" }.to_json)

    expect { client.repository("acme/missing") }.to raise_error(Github::Client::NotFound, /not found/i)
  end

  it "maps rate limit responses and exposes the reset time" do
    stub_request(:get, "#{base}/repos/acme/widgets")
      .to_return(status: 403, headers: { "X-RateLimit-Remaining" => "0", "X-RateLimit-Reset" => "1765000000" },
                 body: { message: "API rate limit exceeded" }.to_json)

    expect { client.repository("acme/widgets") }.to raise_error(Github::Client::RateLimited) do |error|
      expect(error.resets_at).to be_a(Time)
    end
  end

  it "maps server errors" do
    stub_request(:get, "#{base}/repos/acme/widgets").to_return(status: 502, body: "upstream down")

    expect { client.repository("acme/widgets") }.to raise_error(Github::Client::ServerError)
  end

  it "maps network failures" do
    stub_request(:get, "#{base}/repos/acme/widgets").to_timeout

    expect { client.repository("acme/widgets") }.to raise_error(Github::Client::NetworkError)
  end

  it "returns tree entries and the truncation flag" do
    stub_request(:get, "#{base}/repos/acme/widgets/git/trees/main?recursive=1")
      .to_return(status: 200, body: { tree: [ { path: "README.md", type: "blob" } ], truncated: true }.to_json)

    expect(client.tree("acme/widgets", ref: "main")).to eq(
      "entries" => [ { "path" => "README.md", "type" => "blob" } ], "truncated" => true
    )
  end

  it "decodes file contents and treats 404 as nil" do
    content = Base64.strict_encode64("# Widgets\n")
    stub_request(:get, "#{base}/repos/acme/widgets/contents/README.md")
      .to_return(status: 200, body: { content: content, encoding: "base64" }.to_json)
    stub_request(:get, "#{base}/repos/acme/widgets/contents/docs/missing.md")
      .to_return(status: 404, body: { message: "Not Found" }.to_json)

    expect(client.file_text("acme/widgets", "README.md")).to eq("# Widgets\n")
    expect(client.file_text("acme/widgets", "docs/missing.md")).to be_nil
  end

  it "distinguishes vulnerability alerts enabled, disabled and unavailable" do
    enabled = stub_request(:get, "#{base}/repos/acme/enabled/vulnerability-alerts").to_return(status: 204)
    stub_request(:get, "#{base}/repos/acme/disabled/vulnerability-alerts").to_return(status: 404)
    stub_request(:get, "#{base}/repos/acme/forbidden/vulnerability-alerts").to_return(status: 403, body: "{}")

    expect(client.vulnerability_alerts_enabled("acme/enabled")).to be(true)
    expect(enabled).to have_been_requested
    expect(client.vulnerability_alerts_enabled("acme/disabled")).to be(false)
    expect(client.vulnerability_alerts_enabled("acme/forbidden")).to be_nil
  end

  it "rejects invalid repository names before constructing a URL" do
    expect { client.repository("not a repo") }.to raise_error(ArgumentError)
  end

  it "follows GitHub Link headers across pages" do
    stub_request(:get, "#{base}/repos/acme/widgets/commits")
      .with(query: hash_including("page" => "1"))
      .to_return(
        status: 200,
        headers: {
          "Content-Type" => "application/json",
          "Link" => "<#{base}/repos/acme/widgets/commits?page=2>; rel=\"next\""
        },
        body: [ { sha: "a" * 40 } ].to_json
      )
    stub_request(:get, "#{base}/repos/acme/widgets/commits")
      .with(query: hash_including("page" => "2"))
      .to_return(status: 200, headers: { "Content-Type" => "application/json" }, body: [ { sha: "b" * 40 } ].to_json)

    page = client.commits_page("acme/widgets", max_pages: 5)

    expect(page.items.map { |item| item["sha"] }).to eq([ "a" * 40, "b" * 40 ])
    expect(page.metadata).to eq("items" => 2, "pages_fetched" => 2, "complete" => true, "truncated" => false)
  end

  it "maps pagination network failures to NetworkError" do
    stub_request(:get, "#{base}/repos/acme/widgets/commits").with(query: hash_including("page" => "1")).to_timeout

    expect { client.commits_page("acme/widgets") }.to raise_error(Github::Client::NetworkError)
  end

  it "reports a bounded page window as incomplete" do
    stub_request(:get, "#{base}/repos/acme/widgets/commits")
      .with(query: hash_including("page" => "1"))
      .to_return(
        status: 200,
        headers: {
          "Content-Type" => "application/json",
          "Link" => "<#{base}/repos/acme/widgets/commits?page=2>; rel=\"next\""
        },
        body: [ { sha: "a" * 40 } ].to_json
      )

    page = client.commits_page("acme/widgets", max_pages: 1)

    expect(page.metadata).to include("pages_fetched" => 1, "complete" => false, "truncated" => true)
  end
end
