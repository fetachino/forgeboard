require "capybara/rails"
require "capybara/rspec"

Capybara.default_max_wait_time = 5

RSpec.configure do |config|
  config.before(:each, type: :system) do
    driven_by :rack_test
  end

  config.before(:each, type: :system, js: true) do
    driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1000 ] do |driver|
      driver.add_argument("--no-sandbox")
      driver.add_argument("--disable-dev-shm-usage")
    end
  end
end
