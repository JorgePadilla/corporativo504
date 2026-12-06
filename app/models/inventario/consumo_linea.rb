# Una fila del formulario de orden de consumo: producto y cantidad como los escribió la persona.
# Los errores quedan en la fila (errors[:producto_id], errors[:cantidad]) para pintarlos junto a ella.
#
#   linea = Inventario::ConsumoLinea.new(producto_id: "7", cantidad: "2")
#   linea.vacia?               # => false (una fila sin producto ni cantidad se ignora)
#   linea.valid?               # producto activo que no es servicio; cantidad > 0, con tope, UND en enteros
#   linea.cantidad_milesimas   # => 2000
module Inventario
  class ConsumoLinea
    include ActiveModel::Model
    include ActiveModel::Attributes

    attribute :producto_id, :string
    attribute :cantidad, :string

    validate :producto_valido, :cantidad_valida

    def vacia? = producto_id.to_s.strip.empty? && cantidad.to_s.strip.empty?

    # Solo productos activos de la empresa (acts_as_tenant); un id de otra empresa no se encuentra.
    def producto
      return @producto if defined?(@producto)

      id = producto_id.to_s.strip
      @producto = id.match?(/\A\d{1,18}\z/) ? Producto.activos.find_by(id: id) : nil
    end

    # Lo usa Inventario::Consumo para cargar los productos de todas las filas en una consulta.
    def producto=(producto)
      @producto = producto
    end

    # Milésimas (positivas si la cantidad es válida); nil si no se pudo leer.
    def cantidad_milesimas
      Cantidad.parse(cantidad.to_s.strip)
    rescue ArgumentError
      nil
    end

    private
      def producto_valido
        if producto_id.to_s.strip.empty?
          errors.add(:producto_id, :blank)
        elsif producto.nil?
          errors.add(:producto_id, "no existe o está inactivo")
        elsif producto.servicio?
          errors.add(:producto_id, "es un servicio: no lleva inventario")
        end
      end

      def cantidad_valida
        milesimas = cantidad_milesimas
        if cantidad.to_s.strip.empty?
          errors.add(:cantidad, :blank)
        elsif milesimas.nil?
          errors.add(:cantidad, "no es válida: use punto para los decimales (1.5), máximo 3 decimales")
        elsif !milesimas.positive?
          errors.add(:cantidad, :greater_than, count: 0)
        elsif Inventario::Limites.cantidad_excedida?(milesimas)
          errors.add(:cantidad, Inventario::Limites.mensaje_cantidad)
        elsif producto&.unidad == "UND" && (milesimas % Cantidad::ESCALA).nonzero?
          errors.add(:cantidad, "debe ser un número entero: #{producto.nombre} se cuenta por unidad (UND)")
        end
      end
  end
end
