# Escoger caja (pos_root): las cajas activas de las tiendas de la membresía, con su turno.
class Pos::CajasController < Pos::BaseController
  def index
    authorize Caja, :index?, policy_class: Pos::VentaPolicy
    @cajas = Caja.activas.where(tienda: Current.tiendas_permitidas).includes(:tienda).order("tiendas.establecimiento", :punto_emision)
                 .references(:tiendas).to_a
    @sesiones = SesionCaja.abierta.where(caja: @cajas).includes(:usuario).index_by(&:caja_id)
  end
end
