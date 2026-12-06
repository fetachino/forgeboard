require_relative "boot"

require "rails"
# Pick the frameworks you want:
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "action_controller/railtie"
require "action_mailer/railtie"
require "action_view/railtie"
require "action_cable/engine"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module Forgeboard
  class Application < Rails::Application
    config.load_defaults 8.0

    config.autoload_lib(ignore: %w[assets tasks])

    config.time_zone = "UTC"
    config.active_record.default_timezone = :utc

    # Application URL used by mailers and generated links.
    app_url = URI.parse(ENV.fetch("FORGEBOARD_APP_URL", "http://localhost:3000"))
    config.action_mailer.default_url_options = {
      host: app_url.host,
      port: app_url.port,
      protocol: app_url.scheme
    }

    config.generators do |g|
      g.test_framework :rspec,
        fixtures: false,
        view_specs: false,
        helper_specs: false,
        routing_specs: false,
        controller_specs: false
      g.fixture_replacement :factory_bot, dir: "spec/factories"
      g.helper false
      g.stylesheets false
      g.javascripts false
      g.system_tests = nil
    end
  end
end
