# Alta de una tienda (frente admin y consola plataforma). Necesita el tenant de la empresa fijado.
#
#   alta = Admin::AltaTienda.new(tienda, crear_bodega: true)
#   alta.guardar  # => true / false (tienda.errors)
#
# Una caja necesita una bodega de su tienda (cajas.bodega_id NOT NULL). Para que la tienda nueva quede lista
# para su primera caja, se crea su bodega en la misma transacción (la administración de bodegas es de inventario).
class Admin::AltaTienda
  attr_reader :tienda, :bodega

  def initialize(tienda, crear_bodega: true)
    @tienda = tienda
    @crear_bodega = crear_bodega
  end

  def guardar
    guardado = Tienda.transaction do
      raise ActiveRecord::Rollback unless tienda.save(context: :administracion)

      @bodega = Bodega.create!(tienda: tienda, nombre: "Bodega #{tienda.nombre}") if @crear_bodega
      true
    end
    guardado == true
  rescue ActiveRecord::RecordNotUnique
    tienda.errors.add(:establecimiento, :taken)
    false
  end
end
