class FakeGithubClient
  attr_reader :calls

  def initialize(overrides = {})
    @overrides = overrides
    @calls = []
  end

  def authenticated?
    false
  end

  def rate_limit
    { limit: 5000, remaining: 4999, reset_at: Time.zone.parse("2026-12-05 13:00:00 UTC"), resource: "core" }
  end

  def repository(full_name)
    @calls << [ :repository, full_name ]
    raise @overrides[:repository_error] if @overrides[:repository_error]

    {
      "id" => 42,
      "full_name" => full_name,
      "name" => full_name.split("/").last,
      "owner" => { "login" => full_name.split("/").first },
      "description" => "A test repository",
      "default_branch" => "main",
      "private" => false,
      "archived" => false,
      "fork" => false,
      "html_url" => "https://github.com/#{full_name}",
      "language" => "Ruby",
      "license" => { "spdx_id" => "MIT", "name" => "MIT License" },
      "topics" => [ "ruby", "testing" ],
      "stargazers_count" => 42,
      "forks_count" => 4,
      "open_issues_count" => 2,
      "size" => 512,
      "pushed_at" => "2026-11-30T12:00:00Z",
      "created_at" => "2020-01-01T00:00:00Z",
      "updated_at" => "2026-11-30T12:00:00Z"
    }
  end

  def commits_page(full_name, sha: nil, per_page: 100, max_pages: 2)
    page(commits(full_name, sha: sha, per_page: per_page))
  end

  def releases_page(full_name, per_page: 100, max_pages: 2)
    page(releases(full_name, per_page: per_page))
  end

  def pull_requests_page(full_name, state: "open", per_page: 100, max_pages: 2)
    page(pull_requests(full_name, state: state, per_page: per_page))
  end

  def workflow_runs_page(full_name, per_page: 100, max_pages: 2)
    page(workflow_runs(full_name, per_page: per_page)["workflow_runs"])
  end

  def workflows_page(full_name, per_page: 100, max_pages: 1)
    page(workflows(full_name, per_page: per_page)["workflows"])
  end

  def commits(full_name, sha: nil, per_page: 30)
    @calls << [ :commits, full_name ]
    [
      { "sha" => "b" * 40, "html_url" => "https://github.com/#{full_name}/commit/#{"b" * 40}",
        "commit" => { "message" => "Refine the widget\n\nMore detail", "author" => { "name" => "Ada", "date" => "2026-11-30T12:00:00Z" } },
        "author" => { "login" => "ada" } },
      { "sha" => "a" * 40, "html_url" => "https://github.com/#{full_name}/commit/#{"a" * 40}",
        "commit" => { "message" => "Add tests", "author" => { "name" => "Grace", "date" => "2026-11-20T12:00:00Z" } },
        "author" => { "login" => "grace" } }
    ]
  end

  def releases(full_name, per_page: 10)
    [ { "tag_name" => "v1.2.0", "name" => "v1.2.0", "published_at" => "2026-11-25T12:00:00Z",
        "html_url" => "https://github.com/#{full_name}/releases/tag/v1.2.0", "draft" => false, "prerelease" => false } ]
  end

  def pull_requests(full_name, state: "open", per_page: 20)
    [ { "number" => 7, "title" => "Improve docs", "state" => "open", "merged_at" => nil, "draft" => false,
        "html_url" => "https://github.com/#{full_name}/pull/7", "user" => { "login" => "ada" },
        "created_at" => "2026-11-28T12:00:00Z", "updated_at" => "2026-11-29T12:00:00Z" } ]
  end

  def workflow_runs(full_name, per_page: 30)
    { "workflow_runs" => [
      { "id" => 101, "name" => "CI", "status" => "completed", "conclusion" => "success", "head_branch" => "main",
        "event" => "push", "html_url" => "https://github.com/#{full_name}/actions/runs/101",
        "run_started_at" => "2026-11-30T12:00:00Z", "created_at" => "2026-11-30T12:00:00Z", "updated_at" => "2026-11-30T12:10:00Z" },
      { "id" => 100, "name" => "CI", "status" => "completed", "conclusion" => "failure", "head_branch" => "main",
        "event" => "push", "html_url" => "https://github.com/#{full_name}/actions/runs/100",
        "run_started_at" => "2026-11-29T12:00:00Z", "created_at" => "2026-11-29T12:00:00Z", "updated_at" => "2026-11-29T12:10:00Z" }
    ] }
  end

  def workflows(full_name, per_page: 20)
    { "workflows" => [ { "id" => 1, "name" => "CI", "path" => ".github/workflows/ci.yml", "state" => "active" } ] }
  end

  def tree(full_name, ref:, recursive: true)
    raise @overrides[:tree_error] if @overrides[:tree_error]

    {
      "entries" => [
        { "path" => "README.md", "type" => "blob" },
        { "path" => "LICENSE", "type" => "blob" },
        { "path" => "CONTRIBUTING.md", "type" => "blob" },
        { "path" => "Gemfile", "type" => "blob" },
        { "path" => "Gemfile.lock", "type" => "blob" },
        { "path" => "Dockerfile", "type" => "blob" },
        { "path" => ".github/workflows/ci.yml", "type" => "blob" },
        { "path" => "spec/widget_spec.rb", "type" => "blob" },
        { "path" => "docs/architecture.md", "type" => "blob" }
      ],
      "truncated" => false
    }
  end

  def file_text(full_name, path)
    case path
    when "README.md"
      "# Widgets\n\n## Installation\n\nRun bundle install.\n\n## Usage\n\nExample code.\n\n## Testing\n\nRun bundle exec rspec.\n"
    when ".github/workflows/ci.yml"
      "name: CI\non: [push]\njobs:\n  test:\n    runs-on: ubuntu-latest\n    steps:\n      - run: bundle install\n      - run: bundle exec rspec\n"
    else
      "file content"
    end
  end

  def search_issue_count(full_name, type: "issue")
    type == "pr" ? 1 : 2
  end

  def vulnerability_alerts_enabled(full_name)
    true
  end

  private

    def page(items)
      Github::Client::Page.new(
        items: items,
        pages_fetched: 1,
        complete: true,
        truncated: false,
        total_items: items.size
      )
    end
end
