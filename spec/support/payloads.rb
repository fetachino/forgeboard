module SpecPayloads
  module_function

  def complete(overrides = {})
    now = Time.zone.parse("2026-12-01 12:00:00 UTC")
    base = {
      "fetched_at" => now.iso8601,
      "api_version" => "2022-11-28",
      "repository" => {
        "full_name" => "acme/widgets",
        "description" => "A test repository",
        "default_branch" => "main",
        "private" => false,
        "archived" => false,
        "fork" => false,
        "html_url" => "https://github.com/acme/widgets",
        "language" => "Ruby",
        "license" => { "spdx_id" => "MIT", "name" => "MIT License" },
        "topics" => [ "ruby" ],
        "stargazers_count" => 120,
        "forks_count" => 10,
        "open_issues_count" => 3,
        "size" => 800,
        "pushed_at" => (now - 2.days).iso8601,
        "created_at" => (now - 3.years).iso8601
      },
      "counts" => {
        "open_issues" => 3,
        "open_pull_requests" => 1,
        "counts_approximate" => false,
        "commits_reviewed" => 12,
        "commits_last_30_days" => 4,
        "commits_last_90_days" => 10,
        "releases_reviewed" => 3,
        "releases_last_12_months" => 2,
        "total_releases" => 3,
        "workflow_runs_reviewed" => 10,
        "completed_workflow_runs" => 8,
        "ci_successful_runs" => 7,
        "ci_failed_runs" => 1,
        "ci_success_rate" => 87.5,
        "head_sha" => "a" * 40,
        "latest_commit_at" => (now - 2.days).iso8601,
        "latest_release_at" => (now - 10.days).iso8601,
        "latest_release_tag" => "v1.2.0",
        "latest_workflow_conclusion" => "success"
      },
      "tree" => {
        "total_files" => 80,
        "truncated" => false,
        "test_file_count" => 14,
        "test_files" => [ "spec/models/widget_spec.rb", "spec/requests/widgets_spec.rb" ],
        "test_config_paths" => [ ".rspec", "spec/rails_helper.rb" ],
        "workflow_paths" => [ ".github/workflows/ci.yml" ],
        "manifests" => [ "Gemfile", "package.json" ],
        "lockfiles" => [ "Gemfile.lock", "package-lock.json" ],
        "docker_paths" => [ "Dockerfile", "docker-compose.yml" ],
        "community" => {
          "readme" => "README.md",
          "license" => "LICENSE",
          "contributing" => "CONTRIBUTING.md",
          "dependabot" => ".github/dependabot.yml"
        },
        "docs_paths" => [ "docs/architecture.md" ],
        "docs_file_count" => 1,
        "dependabot" => ".github/dependabot.yml",
        "top_level_directories" => [ "app", "spec" ]
      },
      "documentation" => {
        "readme" => {
          "path" => "README.md",
          "present" => true,
          "character_count" => 4200,
          "heading_count" => 9,
          "headings" => [ "Widgets", "Installation", "Usage", "Testing" ],
          "truncated" => false,
          "has_installation_instructions" => true,
          "has_testing_instructions" => true,
          "has_usage_examples" => true
        },
        "files" => {
          "license" => "LICENSE",
          "contributing" => "CONTRIBUTING.md",
          "security" => "SECURITY.md",
          "code_of_conduct" => nil,
          "changelog" => "CHANGELOG.md"
        },
        "docs_directory" => {
          "present" => true,
          "file_count" => 1,
          "paths" => [ "docs/architecture.md" ]
        }
      },
      "testing" => {
        "test_file_count" => 14,
        "framework" => "RSpec",
        "configuration_files" => [ ".rspec", "spec/rails_helper.rb" ],
        "ci_test_commands" => [ "bundle exec rspec" ],
        "detected_test_command" => "bundle exec rspec",
        "test_instructions_in_readme" => true
      },
      "workflows" => {
        "available" => true,
        "configured" => 1,
        "workflow_paths" => [ ".github/workflows/ci.yml" ],
        "test_commands" => [ "bundle exec rspec" ],
        "has_test_job" => true,
        "has_build_job" => true
      },
      "dependencies" => {
        "manifests" => [ "Gemfile", "package.json" ],
        "lockfiles" => [ "Gemfile.lock", "package-lock.json" ],
        "dependabot_config" => ".github/dependabot.yml",
        "renovate_config" => nil,
        "security_alerts" => {
          "available" => true,
          "enabled" => true
        }
      },
      "availability" => {
        "repository" => true, "commits" => true, "releases" => true,
        "pull_requests" => true, "workflow_runs" => true, "workflows" => true,
        "tree" => true, "readme" => true, "security_alerts" => true,
        "issues_search" => true
      },
      "warnings" => []
    }
    deep_merge(base, overrides)
  end

  def deep_merge(left, right)
    left.merge(right) do |_key, old_value, new_value|
      if old_value.is_a?(Hash) && new_value.is_a?(Hash)
        deep_merge(old_value, new_value)
      else
        new_value
      end
    end
  end
end
