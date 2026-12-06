# El supervisor aprueba la diferencia (faltante o sobrante) de un cierre (aprobar_diferencias_cierre).
module Cajas
  class AprobacionesController < BaseController
    def update
      cargar_sesion
      authorize @sesion, :aprobar?
      @sesion.aprobar_diferencia!(supervisor: Current.usuario)
      redirect_back_or_to caja_sesion_path(@sesion),
                          notice: "#{@sesion.resultado_cierre} de #{@sesion.caja.nombre} aprobado."
    rescue SesionCaja::Cuadre::Error => error
      redirect_back_or_to caja_sesion_path(@sesion), alert: error.message
    end
  end
end
