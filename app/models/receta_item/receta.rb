# Frente servicios (clínica): reglas de la receta de un servicio.
#
#   - `producto` es un servicio (solo los servicios tienen receta) e `insumo` no (el insumo lleva stock).
#   - Los dos son de la misma empresa que la fila (acts_as_tenant ya lo exige al buscar; esto es el respaldo para
#     quien arma la fila a mano).
#   - Un insumo no se repite en la misma receta: lo validan el modelo (validates_uniqueness_to_tenant) y el índice
#     único; el editor (Inventario::Receta) lo avisa antes con la fila repetida.
#   - Que el insumo esté activo lo revisa el editor (Inventario::Receta) solo para insumos nuevos: si un
#     insumo se desactiva después, la receta sigue valiendo y la venta lo sigue gastando (el material se usa igual;
#     la desactivación solo evita comprarlo o venderlo). El editor lo marca para que lo cambien.
#
# Toda la receta se guarda de una vez con RecetaItem.reemplazar!(servicio, filas) en una transacción.
module RecetaItem::Receta
  extend ActiveSupport::Concern

  included do
    validate :producto_es_servicio, :insumo_con_stock, :misma_empresa
  end

  class_methods do
    # Reemplaza la receta completa del servicio por `filas` ([{ insumo:, cantidad_milesimas: }]), todo o nada.
    # Lanza ActiveRecord::RecordInvalid con la primera fila inválida. SQLite serializa las escrituras: dos ediciones a
    # la vez no se mezclan, la segunda reemplaza completa a la primera.
    def reemplazar!(servicio, filas)
      transaction(requires_new: true) do
        where(producto_id: servicio.id).delete_all
        filas.each { |fila| create!(producto: servicio, insumo: fila.fetch(:insumo), cantidad_milesimas: fila.fetch(:cantidad_milesimas)) }
        servicio.receta_items.reset
      end
    end
  end

  private
    def producto_es_servicio
      errors.add(:producto, "no es un servicio: solo los servicios tienen receta") if producto && !producto.servicio?
    end

    def insumo_con_stock
      return unless insumo

      if insumo.servicio?
        errors.add(:insumo, "#{insumo.nombre} es un servicio: el insumo debe ser un producto con inventario")
      elsif insumo_id == producto_id
        errors.add(:insumo, "no puede ser el mismo servicio")
      end
    end

    def misma_empresa
      empresas = [ empresa_id, producto&.empresa_id, insumo&.empresa_id ].compact.uniq
      errors.add(:insumo, "no es de esta empresa") if empresas.size > 1
    end
end
