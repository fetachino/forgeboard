FactoryBot.define do
  factory :repository do
    workspace
    sequence(:full_name) { |n| "acme/widgets-#{n}" }
    sequence(:name) { |n| "widgets-#{n}" }
    sequence(:owner_login) { |n| "acme-#{n}" }
    description { "A test repository" }
    default_branch { "main" }
    html_url { "https://github.com/#{full_name}" }
    language { "Ruby" }
    license_key { "MIT" }
    license_name { "MIT License" }
    stargazers_count { 120 }
    forks_count { 10 }
    open_issues_count { 3 }
    pushed_at { 2.days.ago }
    sync_status { "idle" }

    trait :synced do
      sync_status { "completed" }
      synced_at { 1.hour.ago }
      github_id { rand(1_000_000) }
    end

    trait :private_repository do
      private { true }
    end
  end

  factory :repository_snapshot do
    repository
    captured_at { Time.zone.parse("2026-12-01 12:00:00 UTC") }
    commit_sha { "a" * 40 }
    payload { SpecPayloads.complete }
    availability { SpecPayloads.complete["availability"] }
    source { "github_api" }

    trait :incomplete do
      payload do
        SpecPayloads.complete(
          "availability" => { "tree" => false, "commits" => false, "workflows" => false, "readme" => false }
        )
      end
      availability { { "tree" => false, "commits" => false, "workflows" => false, "readme" => false } }
    end
  end

  factory :repository_metric do
    repository
    snapshot { association :repository_snapshot, repository: repository }
    sequence(:name) { |n| "metric_#{n}" }
    value { 42 }
    unit { "count" }
    source { "github" }
    observed_at { Time.current }
  end

  factory :repository_commit do
    repository
    sequence(:sha) { |n| n.to_s.rjust(40, "0") }
    message { "Improve the widget" }
    author_name { "Ada Lovelace" }
    author_login { "ada" }
    committed_at { 2.days.ago }
  end

  factory :release do
    repository
    sequence(:tag_name) { |n| "v1.#{n}.0" }
    name { tag_name }
    published_at { 10.days.ago }
    draft { false }
    prerelease { false }
  end

  factory :pull_request do
    repository
    sequence(:number) { |n| n }
    title { "Improve the widget" }
    state { "open" }
    author_login { "ada" }
    github_updated_at { 1.day.ago }
  end

  factory :workflow_run do
    repository
    sequence(:github_run_id) { |n| n }
    name { "CI" }
    workflow_name { "CI" }
    status { "completed" }
    conclusion { "success" }
    branch { "main" }
    event { "push" }
    run_started_at { 1.day.ago }
  end

  factory :verification_run do
    repository
    association :initiated_by, factory: :user
    mode { "inspection" }
    status { "completed" }
    outcome { "inspection_only" }
    summary { "Inspection completed." }
    checks_passed { 4 }
    checks_failed { 0 }
    checks_unavailable { 0 }
    started_at { 1.minute.ago }
    finished_at { Time.current }
    duration_ms { 250 }

    trait :verified do
      mode { "isolated_execution" }
      outcome { "verified" }
      build_command { "bundle install" }
      test_command { "bundle exec rspec" }
      checks_passed { 6 }
    end

    trait :failed_execution do
      mode { "isolated_execution" }
      outcome { "failed" }
      status { "failed" }
      build_command { "bundle install" }
      test_command { "bundle exec rspec" }
      error_message { "The test command exited with status 1." }
    end
  end

  factory :verification_step do
    verification_run
    sequence(:name) { |n| "Step #{n}" }
    kind { "inspection" }
    status { "passed" }
    sequence(:position) { |n| n }
    details { {} }
  end

  factory :webhook_event do
    repository
    sequence(:delivery_id) { |n| "delivery-#{n}" }
    event { "push" }
    action { nil }
    payload { { "repository" => { "full_name" => repository.full_name } } }
    signature_valid { true }
    status { "pending" }
    received_at { Time.current }
  end
end
