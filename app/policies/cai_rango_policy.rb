# Rangos CAI de la empresa activa (frente admin).
class CaiRangoPolicy < ApplicationPolicy
  def index? = permite?(:gestionar_cai)
  def create? = permite?(:gestionar_cai)

  # Corregir los datos solo mientras no se ha emitido ningún documento con el rango.
  def update? = estado? && !record.con_documentos?

  # Dar de baja o reactivar el rango.
  def estado? = permite?(:gestionar_cai) && tienda_permitida?(record.caja.tienda_id)

  # Mover la serie de la caja al inicio de este rango (Admin::AjusteNumeracion verifica cuándo se puede).
  def ajustar_numeracion? = estado?

  class Scope < Scope
    def resolve
      return scope.none if membresia.nil?

      membresia.tienda_id ? scope.joins(:caja).where(cajas: { tienda_id: membresia.tienda_id }) : scope.all
    end
  end
end
