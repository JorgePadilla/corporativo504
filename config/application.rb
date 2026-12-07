require_relative "boot"

require "rails/all"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module Corporativo504
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks middleware]) # lib/middleware se carga con require (se usa al armar la pila)

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # Honduras (UTC-6 todo el año). La base guarda UTC; los reportes y cierres
    # se calculan en hora de Honduras (ver Reportes::Periodo).
    config.time_zone = "America/Tegucigalpa"
    config.active_record.default_timezone = :utc
    config.beginning_of_week = :monday

    config.i18n.default_locale = :es
    config.i18n.available_locales = [ :es ]
    config.i18n.load_path += Dir[Rails.root.join("config/locales/**/*.yml")]

    # db/structure.sql es la fuente de verdad del esquema: conserva vistas,
    # índices parciales, CHECKs y COLLATE NOCASE que schema.rb pierde.
    config.active_record.schema_format = :sql

    # Sin variantes de imágenes: image_processing se quitó del Gemfile
    # (1.x tenía avisos críticos y 2.x exige ruby-vips, que no está en el stack).
    config.active_storage.variant_processor = :disabled
    # Sin rutas públicas de Active Storage: un archivo (la foto de una compra) solo se sirve por el controlador de su
    # registro, que autoriza con la empresa y el rol.
    config.active_storage.draw_routes = false

    # Nombre visible de la app: nunca se escribe en el código ni en las vistas.
    config.x.app_name = ENV.fetch("APP_NAME", "Corporativo 504")
  end
end
