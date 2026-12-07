# Frente dueño: inventario (docs/CONTRATOS.md). Aquí va lo que ese frente agrega a Bodega,
# para no editar app/models/bodega.rb (que es de la fundación).
#
# Las reglas del formulario de bodegas corren solo en el contexto :inventario (bodega.save(context: :inventario)),
# para no cambiar lo que aceptan seeds, fixtures ni otros frentes.
module Bodega::Almacen
  extend ActiveSupport::Concern

  included do
    scope :ordenadas, -> { order(:nombre, :id) }

    validate :se_puede_desactivar, on: :inventario
  end

  # "Bodega Centro · Tienda Centro" (para escoger bodega cuando hay varias tiendas).
  def nombre_con_tienda = [ nombre, tienda&.nombre ].compact.join(" · ")

  private
    # Desactivar deja la bodega fuera de compras, traslados y ajustes. Si una caja activa vende desde ella o le
    # queda stock, ese stock quedaría varado (y el valor del inventario no cuadraría entre pantallas).
    def se_puede_desactivar
      return unless persisted? && will_save_change_to_activa? && !activa?

      cajas = Caja.activas.where(bodega_id: id).order(:nombre).pluck(:nombre)
      if cajas.any?
        errors.add(:base, "No se puede desactivar: la usa una caja activa (#{cajas.join(', ')}). " \
                          "Asígnele otra bodega en Administración › Cajas o desactive la caja primero")
      end
      if Existencia.where(bodega_id: id).where.not(cantidad_milesimas: 0).exists?
        errors.add(:base, "No se puede desactivar: tiene existencias; trasládelas o ajústelas a cero primero")
      end
    end
end
