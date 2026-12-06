# Frente caja. Entradas y salidas de efectivo (registrar_movimientos_caja: admin, supervisor, cajero),
# solo en un turno que el usuario puede operar (el cajero, el suyo; el supervisor, los de su tienda).
class MovimientoCajaPolicy < ApplicationPolicy
  def create?
    permite?(:registrar_movimientos_caja) && record.sesion_caja.present? &&
      SesionCajaPolicy.new(membresia, record.sesion_caja).show?
  end
end
