# Una línea de la factura del proveedor en el formulario de compra (Inventario::Compra): producto, cantidad y costo
# unitario, tal como los escribió la persona. Cada línea guarda sus propios errores para mostrarlos junto a su fila.
#
#   linea = Inventario::CompraLinea.new(producto_id: 7, cantidad: "10", costo: "85.50")
#   linea.valid?              # producto activo que no es servicio, cantidad > 0 (entera en UND), costo válido
#   linea.cantidad_milesimas  # => 10_000
#   linea.costo_centavos      # => 8_550
#   linea.subtotal_centavos   # => 85_500 (cantidad × costo / 1000, medio centavo hacia arriba)
module Inventario
  class CompraLinea
    include ActiveModel::Model
    include ActiveModel::Attributes

    UNIDADES_ENTERAS = %w[UND].freeze

    attribute :producto_id, :string
    attribute :cantidad, :string
    attribute :costo, :string

    validates :producto_id, presence: true
    validate :producto_valido, :cantidad_valida, :costo_valido

    # Las filas totalmente vacías del formulario no cuentan.
    def vacia? = [ producto_id, cantidad, costo ].all? { |valor| valor.to_s.strip.empty? }

    # Solo ids escritos como número: "7abc" no se convierte en 7.
    def producto
      return @producto if defined?(@producto)

      id = producto_id.to_s.strip
      @producto = id.match?(/\A\d{1,18}\z/) ? Producto.activos.find_by(id: id.to_i) : nil
    end

    def cantidad_milesimas
      Cantidad.parse(cantidad.to_s.strip)
    rescue ArgumentError
      nil
    end

    def costo_centavos
      Inventario::Montos.centavos(costo)
    rescue ArgumentError
      nil
    end

    # Entero: Σ de estos es el total de la compra. nil si falta la cantidad o el costo.
    def subtotal_centavos
      cantidad = cantidad_milesimas
      costo = costo_centavos
      return nil unless cantidad.is_a?(Integer) && costo.is_a?(Integer)

      (cantidad * costo + Cantidad::ESCALA / 2) / Cantidad::ESCALA
    end

    private
      def producto_valido
        return if producto_id.to_s.strip.empty?

        if producto.nil?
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
        elsif producto && UNIDADES_ENTERAS.include?(producto.unidad.to_s.upcase) && (milesimas % Cantidad::ESCALA).nonzero?
          errors.add(:cantidad, "debe ser un número entero: #{producto.nombre} se compra por unidad (UND)")
        end
      end

      def costo_valido
        if costo.to_s.strip.empty?
          errors.add(:costo, :blank)
        elsif costo_centavos.nil?
          errors.add(:costo, "no es un monto válido: use punto para los centavos (17.50)")
        elsif Inventario::Limites.monto_excedido?(costo_centavos)
          errors.add(:costo, Inventario::Limites.mensaje_monto)
        end
      end
  end
end
