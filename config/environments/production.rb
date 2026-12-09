require "active_support/core_ext/integer/time"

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

  # kamal-proxy termina el SSL (config/deploy.yml: proxy.ssl): la app confía en que todo llega por HTTPS.
  config.assume_ssl = true

  # Todo por HTTPS: HSTS y cookies con la marca Secure (la de sesión es permanente).
  config.force_ssl = true

  # corporativo504.com y www llegan al mismo servidor: se mandan a app.corporativo504.com (lib/middleware/dominio_canonico.rb).
  require Rails.root.join("lib/middleware/dominio_canonico").to_s
  config.middleware.insert_before 0, Middleware::DominioCanonico, host: ENV.fetch("APP_HOST", "app.corporativo504.com")

  # El chequeo de salud de kamal-proxy entra por HTTP directo al contenedor.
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

  # Correo con Resend por SMTP (RUNBOOK.md, "Correo"). Un error de envío falla el job (y se reintenta, ver
  # config/initializers/correo.rb) en vez de perderse en silencio.
  config.action_mailer.raise_delivery_errors = true

  # Set host to be used by links generated in mailer templates.
  # El enlace de "Cambie su contraseña" lleva un token: debe apuntar al dominio real de la app.
  config.action_mailer.default_url_options = { host: ENV.fetch("APP_HOST", "app.corporativo504.com"), protocol: "https" }

  # RESEND_API_KEY viene de .kamal/secrets (bin/kamal-secreto): si falta en kamal.env, el deploy se detiene.
  config.action_mailer.delivery_method = :smtp
  config.action_mailer.smtp_settings = {
    address: "smtp.resend.com",
    port: 587,
    user_name: "resend",
    password: ENV["RESEND_API_KEY"],
    authentication: :plain,
    enable_starttls_auto: true,
    open_timeout: 10,
    read_timeout: 15
  }

  # Enable locale fallbacks for I18n (makes lookups for any locale fall back to
  # the I18n.default_locale when a translation cannot be found).
  config.i18n.fallbacks = true

  # Do not dump schema after migrations.
  config.active_record.dump_schema_after_migration = false

  # Only use :id for inspections in production.
  config.active_record.attributes_for_inspect = [ :id ]

  # Enable DNS rebinding protection and other `Host` header attacks.
  # config.hosts = [
  #   "example.com",     # Allow requests from example.com
  #   /.*\.example\.com/ # Allow requests from subdomains like `www.example.com`
  # ]
  #
  # Skip DNS rebinding protection for the default health check endpoint.
  # config.host_authorization = { exclude: ->(request) { request.path == "/up" } }
end
