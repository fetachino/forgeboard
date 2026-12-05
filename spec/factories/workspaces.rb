FactoryBot.define do
  factory :workspace do
    association :owner, factory: :user
    sequence(:name) { |n| "Workspace #{n}" }
    sequence(:slug) { |n| "workspace-#{n}" }
  end

  factory :membership do
    workspace
    user
    role { "member" }

    trait :owner do
      role { "owner" }
    end
  end
end
