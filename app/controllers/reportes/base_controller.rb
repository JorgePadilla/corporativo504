# Base de los controladores del frente reportes: periodo, fecha (hora de Honduras) y tienda de los filtros.
# La tienda siempre sale de Current.tiendas_permitidas: un supervisor limitado a una tienda no ve las demás.
module Reportes
  class BaseController < ApplicationController
    permitir_formatos :xlsx, :pdf, :text
    helper_method :periodo, :fecha, :tienda, :tiendas_disponibles, :parametros_filtro

    private
      def periodo = Cierre.periodo_valido(params[:periodo])

      def fecha
        @fecha ||= begin
          Date.iso8601(params[:fecha].to_s)
        rescue ArgumentError, TypeError
          Periodo.hoy
        end
      end

      def tiendas_disponibles = @tiendas_disponibles ||= Current.tiendas_permitidas.order(:establecimiento).to_a

      # La tienda escogida en el filtro (nil = todas las permitidas). Una tienda ajena o no permitida se ignora.
      def tienda
        return @tienda if defined?(@tienda)

        @tienda = tiendas_disponibles.find { |t| t.id.to_s == params[:tienda_id].to_s }
      end

      def tiendas = tienda ? Tienda.where(id: tienda.id) : Current.tiendas_permitidas

      def parametros_filtro = { periodo: periodo, fecha: fecha.iso8601, tienda_id: tienda&.id }.compact

      def encabezado_pdf(titulo, subtitulo)
        { empresa: Current.empresa, titulo: titulo, subtitulo: subtitulo,
          tienda: tienda&.nombre || (tiendas_disponibles.one? ? tiendas_disponibles.first.nombre : "Todas las tiendas") }
      end

      def enviar_pdf(documento, nombre)
        send_data documento.render, filename: nombre, type: "application/pdf", disposition: "attachment"
      end

      def enviar_texto(contenido, nombre)
        send_data contenido, filename: nombre, type: "text/plain; charset=utf-8", disposition: "attachment"
      end
  end
end
