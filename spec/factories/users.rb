FactoryBot.define do
  factory :user do
    sequence(:email_address) { |n| "user#{n}@example.com" }
    sequence(:name) { |n| "Test User #{n}" }
    password { "forgeboard-test-123" }
    password_confirmation { "forgeboard-test-123" }

    trait :github_connected do
      github_uid { 123_456 }
      github_login { "octocat" }
      github_connected_at { Time.current }
      github_token { "ghp_test_token" }
    end
  end
end
