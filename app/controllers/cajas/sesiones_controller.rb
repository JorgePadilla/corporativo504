# Turno de caja: resumen, movimientos de efectivo y, ya cerrado, el resultado del cierre y su aprobación.
module Cajas
  class SesionesController < BaseController
    def show
      cargar_sesion
      authorize @sesion
      @movimientos = @sesion.movimientos_caja.includes(:usuario).recientes
      @movimiento = MovimientoCaja.new(sesion_caja: @sesion, tipo: "salida")
    end
  end
end
