source "https://rubygems.org"

# Ruby web framework
gem "rails", "~> 8.0.5", ">= 8.0.5.2"

# Asset pipeline, JavaScript and styling
gem "propshaft"
gem "importmap-rails"
gem "turbo-rails"
gem "stimulus-rails"
gem "tailwindcss-rails", "~> 4.7"

# Database and web server
gem "pg", "~> 1.5"
gem "puma", ">= 6.0"

# Authentication and encryption
gem "bcrypt", "~> 3.1"

# GitHub REST API client
gem "faraday", "~> 2.15"

# Rails 8.0's Active Support JSON integration is not compatible with json 3.x.
gem "json", "~> 2.10"

# Durable cache and background job backend (PostgreSQL backed)
gem "solid_cache"
gem "solid_queue", "~> 1.7"

# Performance and platform helpers
gem "bootsnap", require: false
gem "tzinfo-data", platforms: %i[ windows jruby ]

group :development, :test do
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"
  gem "brakeman", require: false
  gem "rubocop-rails-omakase", require: false
  gem "bundler-audit", require: false

  gem "rspec-rails", "~> 8.1"
  gem "factory_bot_rails", "~> 6.4"
  gem "webmock", "~> 3.24"
  gem "dotenv-rails", "~> 3.2"
end

group :test do
  gem "capybara", "~> 3.40"
  gem "selenium-webdriver", "~> 4.0"
end

group :development do
  gem "foreman", require: false
  gem "web-console"
end
