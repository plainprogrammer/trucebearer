require "active_support/core_ext/integer/time"
require_relative "../../lib/cable_origins"
require_relative "../../lib/sign_in_settings"

Rails.application.configure do
  # Settings specified here will take precedence over those in config/application.rb.

  # Code is not reloaded between requests.
  config.enable_reloading = false

  # Eager load code on boot for better performance and memory savings (ignored by Rake tasks).
  config.eager_load = true

  # Full error reports are disabled.
  config.consider_all_requests_local = false

  # Turn on fragment caching in view templates.
  config.action_controller.perform_caching = true

  # Cache assets for far-future expiry since they are all digest stamped.
  config.public_file_server.headers = { "cache-control" => "public, max-age=#{1.year.to_i}" }

  # Enable serving of images, stylesheets, and JavaScripts from an asset server.
  # config.asset_host = "http://assets.example.com"

  # Store uploaded files on the local file system (see config/storage.yml for options).
  config.active_storage.service = :local

  # Assume all access to the app is happening through a SSL-terminating reverse proxy.
  config.assume_ssl = true

  # Origins besides the app's own that may open the live-update socket. Unset keeps Rails' default: only the app's own
  # address (docs/behavior/live-updates.md, "Live status"; README "Live updates").
  config.action_cable.allowed_request_origins = CableOrigins.parse(ENV["TRUCEBEARER_CABLE_ORIGINS"])

  # Force all access to the app over SSL, use Strict-Transport-Security, and use secure cookies.
  config.force_ssl = true

  # Skip http-to-https redirect for the default health check endpoint.
  config.ssl_options = { redirect: { exclude: ->(request) { request.path == "/up" } } }

  # Log to STDOUT with the current request id as a default log tag.
  config.log_tags = [ :request_id ]
  config.logger   = ActiveSupport::TaggedLogging.logger(STDOUT)

  # Change to "debug" to log everything (including potentially personally-identifiable information!).
  config.log_level = ENV.fetch("RAILS_LOG_LEVEL", "info")

  # Prevent health checks from clogging up the logs.
  config.silence_healthcheck_path = "/up"

  # Don't log any deprecations.
  config.active_support.report_deprecations = false

  # Replace the default in-process memory cache store with a durable alternative.
  config.cache_store = :solid_cache_store

  # Replace the default in-process and non-durable queuing backend for Active Job.
  config.active_job.queue_adapter = :solid_queue
  config.solid_queue.connects_to = { database: { writing: :queue } }

  # Ignore bad email addresses and do not raise email delivery errors.
  # Set this to true and configure the email server for immediate delivery to raise delivery errors.
  # config.action_mailer.raise_delivery_errors = false

  # Sign-in mail. SMTP only when TRUCEBEARER_SMTP_ADDRESS, TRUCEBEARER_MAIL_FROM and TRUCEBEARER_HOST are all set;
  # otherwise nothing is delivered and the sign-in link and code go to the log. The link is built from TRUCEBEARER_HOST, not
  # from a request, so there is no default_url_options host here.
  if SignInSettings.mail_on?
    config.action_mailer.delivery_method = :smtp
    config.action_mailer.smtp_settings = SignInSettings.smtp_settings
  end
  config.action_mailer.raise_delivery_errors = true
  config.action_mailer.logger = nil # the mailer prints whole messages at debug level, links and codes included

  # Enable locale fallbacks for I18n (makes lookups for any locale fall back to
  # the I18n.default_locale when a translation cannot be found).
  config.i18n.fallbacks = true

  # Do not dump schema after migrations.
  config.active_record.dump_schema_after_migration = false

  # Only use :id for inspections in production.
  config.active_record.attributes_for_inspect = [ :id ]

  # Enable DNS rebinding protection and other `Host` header attacks. The public host name is one variable, TRUCEBEARER_HOST,
  # shared with kamal-proxy's host in config/deploy.yml (Issue #30). Unset keeps Rails' default, which allows every host.
  # Stray spaces are dropped and a blank value counts as unset.
  allowed_host = ENV["TRUCEBEARER_HOST"].to_s.strip.presence
  config.hosts = [ allowed_host ] if allowed_host

  # Skip DNS rebinding protection for the default health check endpoint, which kamal-proxy calls on the container directly.
  config.host_authorization = { exclude: ->(request) { request.path == "/up" } }
end
