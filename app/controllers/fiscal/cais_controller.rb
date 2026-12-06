# Salud del CAI por caja (solo lectura): facturas (01) y notas de crédito (06) de las cajas de las tiendas de la
# membresía, con el aviso de "por vencer" y el bloqueo de vencido o agotado (Facturacion::SaludCai).
# Registrar el CAI nuevo es del administrador (frente admin).
class Fiscal::CaisController < ApplicationController
  helper Fiscal::VistasHelper

  def index
    authorize %i[fiscal cai], :index?
    cajas = Caja.activas.where(tienda_id: Current.tiendas_permitidas.select(:id)).includes(:tienda).order(:tienda_id, :punto_emision)
    @saludes = cajas.flat_map { |caja| Facturacion::SaludCai.de_caja(caja) }
    @gestionar_cai = Permisos.permite?(Current.rol, :gestionar_cai)
  end
end
