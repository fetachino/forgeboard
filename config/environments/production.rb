require "active_support/core_ext/integer/time"

Rails.application.configure do
  config.enable_reloading = false
  config.eager_load = true
  config.consider_all_requests_local = false
  config.action_controller.perform_caching = true
  config.public_file_server.headers = { "cache-control" => "public, max-age=#{1.year.to_i}" }

  # TLS is normally terminated by a reverse proxy. Enable this when the app is
  # served over HTTPS so cookies are marked secure and HTTP redirects to HTTPS.
  force_ssl = ENV.fetch("FORGEBOARD_FORCE_SSL", "false") == "true"
  config.assume_ssl = force_ssl
  config.force_ssl = force_ssl

  config.log_tags = [ :request_id ]
  config.logger   = ActiveSupport::TaggedLogging.logger(STDOUT)
  config.log_level = ENV.fetch("RAILS_LOG_LEVEL", "info")
  config.silence_healthcheck_path = "/up"
  config.active_support.report_deprecations = false

  config.cache_store = :solid_cache_store
  config.active_job.queue_adapter = :solid_queue
  config.solid_queue.connects_to = { database: { writing: :queue } }

  config.action_mailer.perform_caching = false
  config.action_mailer.raise_delivery_errors = true

  config.i18n.fallbacks = true
  config.active_record.dump_schema_after_migration = false
  config.active_record.attributes_for_inspect = [ :id ]

  allowed_hosts = ENV.fetch("FORGEBOARD_ALLOWED_HOSTS", "").split(",").map(&:strip).reject(&:empty?)
  config.hosts = allowed_hosts if allowed_hosts.any?
  config.host_authorization = { exclude: ->(request) { request.path == "/up" } }
end
