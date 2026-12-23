# Libro Mayor de una cuenta (cuenta_id; por omisión Caja general) en el rango, opcionalmente de una tienda.
module Contabilidad
  class MayorController < BaseController
    permitir_formatos :xlsx, :pdf

    def show
      authorize [ :contabilidad, :libro ], :show?
      @cuentas = CuentaContable.en_orden.to_a
      @cuenta = @cuentas.find { |c| c.id.to_s == params[:cuenta_id].to_s } || @cuentas.find { |c| c.codigo == "110101" } || @cuentas.first
      @mayor = @cuenta && Mayor.new(cuenta: @cuenta, desde:, hasta:, tienda: tienda_filtro)
      return head(:not_found) if @mayor.nil? && !request.format.html?
      return if @mayor.nil?

      respond_to do |format|
        format.html
        format.xlsx { render xlsx: "show", filename: "mayor-#{@cuenta.codigo}-#{desde.iso8601}-#{hasta.iso8601}.xlsx" }
        format.pdf { enviar_pdf Pdf::Mayor.new(@mayor, **encabezado_pdf("Libro Mayor · #{@cuenta.etiqueta}")), "mayor-#{@cuenta.codigo}-#{desde.iso8601}.pdf" }
      end
    end
  end
end
