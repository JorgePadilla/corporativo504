# Entradas y salidas de efectivo del turno, con motivo (registrar_movimientos_caja).
module Cajas
  class MovimientosController < BaseController
    def create
      cargar_sesion(params[:sesion_id])
      datos = params.expect(movimiento: %i[tipo monto motivo])
      movimiento = MovimientoCaja.new(sesion_caja: @sesion, usuario: Current.usuario)
      authorize movimiento

      movimiento.assign_attributes(tipo: datos[:tipo].presence, motivo: datos[:motivo].to_s.strip,
                                   monto_centavos: Cajas::Monto.parse(datos[:monto]))
      if movimiento.save
        palabra = movimiento.tipo_entrada? ? "Entrada" : "Salida"
        redirect_to caja_sesion_path(@sesion), notice: "#{palabra} de #{Dinero.lempiras(movimiento.monto_centavos)} registrada."
      else
        redirect_to caja_sesion_path(@sesion), alert: movimiento.errors.full_messages.to_sentence
      end
    rescue ArgumentError, ActiveModel::RangeError => error
      redirect_to caja_sesion_path(@sesion), alert: error.message
    end
  end
end
