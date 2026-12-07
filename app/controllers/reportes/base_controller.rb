# Base de los controladores del frente reportes: periodo, fecha (hora de Honduras) y tienda de los filtros.
# La tienda siempre sale de Current.tiendas_permitidas: un supervisor limitado a una tienda no ve las demás.
module Reportes
  class BaseController < ApplicationController
    permitir_formatos :xlsx, :pdf, :text
    helper_method :periodo, :fecha, :tienda, :tiendas_disponibles, :parametros_filtro, :nombre_tiendas

    # Módulo que deben tener las tiendas del reporte (tiendas.modulos). Las exportaciones al SAR lo quitan: son
    # obligaciones fiscales y deben cubrir todas las tiendas.
    class_attribute :modulo_requerido, default: :reportes

    private
      def periodo = Cierre.periodo_valido(params[:periodo])

      def fecha
        @fecha ||= begin
          Date.iso8601(params[:fecha].to_s)
        rescue ArgumentError, TypeError
          Periodo.hoy
        end
      end

      def tiendas_disponibles
        @tiendas_disponibles ||= Current.tiendas_permitidas.order(:establecimiento).to_a
                                        .select { |t| modulo_requerido.nil? || t.modulo?(modulo_requerido) }
      end

      # La tienda escogida en el filtro (nil = todas las permitidas). Una tienda ajena o no permitida se ignora.
      def tienda
        return @tienda if defined?(@tienda)

        @tienda = tiendas_disponibles.find { |t| t.id.to_s == params[:tienda_id].to_s }
      end

      def tiendas = Tienda.where(id: tienda ? tienda.id : tiendas_disponibles.map(&:id))

      # Lo que cubre el reporte, para el encabezado en pantalla, Excel y PDF: la tienda escogida, la única que la
      # membresía ve (un supervisor limitado a una tienda) o todas.
      def nombre_tiendas = tienda&.nombre || (tiendas_disponibles.one? ? tiendas_disponibles.first.nombre : "Todas las tiendas")

      def parametros_filtro = { periodo: periodo, fecha: fecha.iso8601, tienda_id: tienda&.id }.compact

      def encabezado_pdf(titulo, subtitulo)
        { empresa: Current.empresa, titulo: titulo, subtitulo: subtitulo,
          tienda: nombre_tiendas }
      end

      def enviar_pdf(documento, nombre)
        send_data documento.render, filename: nombre, type: "application/pdf", disposition: "attachment"
      end

      def enviar_texto(contenido, nombre)
        send_data contenido, filename: nombre, type: "text/plain; charset=utf-8", disposition: "attachment"
      end
  end
end
