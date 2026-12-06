# Cajas de las tiendas permitidas: cuáles tienen turno abierto, abrir, ir a vender o cerrar,
# diferencias por aprobar y cierres recientes.
module Cajas
  class CajasController < BaseController
    CIERRES_RECIENTES = 20

    def index
      authorize SesionCaja, :index?

      @cajas = Caja.activas.where(tienda: Current.tiendas_permitidas.activas).includes(:tienda)
                   .order("tiendas.establecimiento", :punto_emision).references(:tiendas)
      @abiertas = SesionCaja.abierta.where(caja: @cajas).includes(:usuario).index_by(&:caja_id)
      # La vista y la política leen turno.caja: se usa la caja ya cargada (con su tienda), sin otra consulta.
      @cajas.each { |caja| @abiertas[caja.id]&.caja = caja }
      turnos = policy_scope(SesionCaja).includes(:usuario, :supervisor, caja: :tienda)
      @cierres = turnos.cerradas.order(cerrada_at: :desc).limit(CIERRES_RECIENTES)
      @por_aprobar = turnos.por_aprobar.order(cerrada_at: :desc).select { |s| policy(s).aprobar? }
    end
  end
end
