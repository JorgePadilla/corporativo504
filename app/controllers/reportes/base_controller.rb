# Base de los controladores del frente reportes: periodo, fecha (hora de Honduras) y tiendas de los filtros.
# La tienda siempre sale de Current.tiendas_permitidas: un supervisor limitado a una tienda no ve las demás.
module Reportes
  class BaseController < ApplicationController
    permitir_formatos :xlsx, :pdf, :text
    helper_method :periodo, :fecha, :tienda, :tiendas_disponibles, :tiendas_escogidas, :todas_las_tiendas?,
                  :parametros_filtro, :nombre_tiendas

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

      # Tiendas escogidas en el filtro: tienda_ids[] (varias casillas) o tienda_id (una; enlaces anteriores).
      # Solo cuentan las de tiendas_disponibles: una tienda ajena, de otra empresa o sin el módulo se ignora.
      # Si no queda ninguna (o no se escogió nada), el reporte cubre todas las disponibles.
      def tiendas_escogidas
        @tiendas_escogidas ||= begin
          ids = ids_de_tienda_pedidos
          escogidas = tiendas_disponibles.select { |t| ids.include?(t.id.to_s) }
          escogidas.presence || tiendas_disponibles
        end
      end

      # Ids pedidos como texto. Un parámetro malformado (hash, anidado) no da 500: no coincide con ninguna tienda.
      def ids_de_tienda_pedidos
        valor = params[:tienda_ids].presence || params[:tienda_id]
        lista = valor.is_a?(Array) ? valor : [ valor ]
        lista.map { |id| id.is_a?(String) || id.is_a?(Integer) ? id.to_s : "" }
      end

      def todas_las_tiendas? = tiendas_escogidas.size == tiendas_disponibles.size

      # La tienda escogida cuando es una sola (nil = varias o todas).
      def tienda = (tiendas_escogidas.first if tiendas_escogidas.one?)

      def tiendas = Tienda.where(id: tiendas_escogidas.map(&:id))

      # Lo que cubre el reporte, para el encabezado en pantalla, Excel y PDF: la tienda escogida, la única que la
      # membresía ve (un supervisor limitado a una tienda), las escogidas o todas.
      def nombre_tiendas
        return tienda.nombre if tienda
        return "Todas las tiendas" if todas_las_tiendas?

        tiendas_escogidas.map(&:nombre).to_sentence
      end

      # Filtros para los enlaces (Excel, PDF, pestañas): una tienda va como tienda_id; varias, como tienda_ids[].
      def parametros_filtro
        filtro = { periodo: periodo, fecha: fecha.iso8601 }
        return filtro if todas_las_tiendas?
        return filtro.merge(tienda_id: tienda.id) if tienda

        filtro.merge(tienda_ids: tiendas_escogidas.map(&:id))
      end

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
