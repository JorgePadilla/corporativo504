# Base de los controladores del frente contabilidad. Todo lo de este frente pide, en su política, el permiso y que la
# empresa tenga el módulo (ApplicationPolicy#contabilidad?); lo que registra pide además contabilidad_activa?
# (pausado = solo lectura). Filtros de los libros: desde / hasta (por omisión, el mes de hoy) y tienda (centro de costo).
module Contabilidad
  class BaseController < ApplicationController
    helper_method :empresa_contable, :desde, :hasta, :tienda_filtro, :tiendas_filtro, :parametros_libro, :nivel_filtro

    private
      def empresa_contable = Current.empresa

      def desde = @desde ||= fecha_param(:desde) || Reportes::Periodo.hoy.beginning_of_month
      def hasta = @hasta ||= [ fecha_param(:hasta) || Reportes::Periodo.hoy, desde ].max

      def tiendas_filtro = @tiendas_filtro ||= Current.tiendas_permitidas.order(:establecimiento).to_a
      def tienda_filtro = @tienda_filtro ||= tiendas_filtro.find { |t| t.id.to_s == params[:tienda_id].to_s }

      def parametros_libro(**extra) = { desde: desde.iso8601, hasta: hasta.iso8601, tienda_id: tienda_filtro&.id, nivel: nivel_filtro }.compact.merge(extra)

      # Profundidad del catálogo en los estados financieros (nil = todas las cuentas).
      def nivel_filtro = @nivel_filtro ||= params[:nivel].to_s.match?(/\A[1-9]\z/) ? params[:nivel].to_i : nil

      def fecha_param(nombre)
        Date.iso8601(params[nombre].to_s)
      rescue ArgumentError, TypeError
        nil
      end

      def encabezado_pdf(titulo)
        { empresa: Current.empresa, titulo: titulo, tienda: tienda_filtro&.nombre || "Todas las tiendas",
          subtitulo: "Del #{Reportes::Formato.fecha(desde)} al #{Reportes::Formato.fecha(hasta)}" }
      end

      def enviar_pdf(documento, nombre)
        send_data documento.render, filename: nombre, type: "application/pdf", disposition: "attachment"
      end
  end
end
