# Manda a la app cualquier otro nombre que llegue al servidor: corporativo504.com y www.corporativo504.com apuntan al
# mismo droplet (registros A en Namecheap) y kamal-proxy les saca el certificado, pero la app vive en
# app.corporativo504.com. Redirección permanente al mismo camino; el destino es siempre el host fijo (no abre una
# redirección a otro sitio). /up queda fuera: el chequeo de salud de kamal-proxy no manda el host de la app.
#   config.middleware.insert_before 0, Middleware::DominioCanonico, host: "app.corporativo504.com"
module Middleware
  class DominioCanonico
    def initialize(app, host:)
      @app = app
      @host = host
    end

    def call(env)
      solicitud = Rack::Request.new(env)
      return @app.call(env) if solicitud.host == @host || solicitud.path_info == "/up"

      destino = "https://#{@host}#{solicitud.fullpath}"
      [ 301, { "location" => destino, "content-type" => "text/plain", "cache-control" => "max-age=3600" }, [ "Moved to #{destino}" ] ]
    end
  end
end
