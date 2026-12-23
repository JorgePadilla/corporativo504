# Cuentas de enlace (a qué cuenta va cada parte de las partidas automáticas) y categorías de gasto con su cuenta.
# Una sola pantalla con un formulario; se guardan todas o ninguna.
module Contabilidad
  class EnlacesController < BaseController
    def index
      authorize [ :contabilidad, CuentaEnlace ]
      cargar
    end

    def update
      authorize [ :contabilidad, CuentaEnlace ], :update?
      enlaces = params.fetch(:enlaces, {}).permit(CatalogoBase::ENLACES.keys).to_h
      categorias = params.fetch(:categorias, {}).permit(*CategoriaGasto.pluck(:codigo)).to_h

      CuentaEnlace.transaction do
        enlaces.each do |clave, cuenta_id|
          CuentaEnlace.find_or_initialize_by(clave: clave, tienda_id: nil).update!(cuenta_contable: cuenta(cuenta_id))
        end
        categorias.each { |codigo, cuenta_id| CategoriaGasto.find_by!(codigo: codigo).update!(cuenta_contable: cuenta(cuenta_id)) }
      end
      redirect_to contabilidad_enlaces_path, notice: "Cuentas de enlace guardadas."
    rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotFound => error
      cargar
      flash.now[:alert] = "No se guardó: #{error.is_a?(ActiveRecord::RecordInvalid) ? error.record.errors.full_messages.to_sentence : "una cuenta no existe"}."
      render :index, status: :unprocessable_content
    end

    private
      def cargar
        @enlaces = CuentaEnlace.where(tienda_id: nil).includes(:cuenta_contable).index_by(&:clave)
        @categorias = CategoriaGasto.order(:nombre).includes(:cuenta_contable).to_a
        @cuentas = CuentaContable.activas.de_movimiento.en_orden.to_a
      end

      def cuenta(id) = CuentaContable.find(id)
  end
end
