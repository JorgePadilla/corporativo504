# Compra: entrada de inventario con costo unitario y proveedor (texto). El kardex recalcula el costo promedio.
#   Inventario::Compra.new(bodegas:, usuario:, bodega_id:, producto_id:, cantidad: "12", costo: "17.50",
#                          proveedor: "Distribuidora X", referencia: "F-001-123").guardar
module Inventario
  class Compra < Formulario
    attribute :bodega_id, :integer
    attribute :costo, :string
    attribute :proveedor, :string
    attribute :referencia, :string

    attr_reader :resultado

    validates :bodega_id, :proveedor, presence: true
    validates :proveedor, :referencia, length: { maximum: 120 }
    validate :bodega_existe, :costo_valido

    def bodega = @bodega ||= bodega_permitida(bodega_id)

    def costo_centavos
      Inventario::Montos.centavos(costo)
    rescue ArgumentError
      nil
    end

    private
      def registrar!
        @resultado = kardex!(bodega: bodega, tipo: :compra, cantidad_milesimas: cantidad_milesimas,
                             costo_unit_centavos: costo_centavos, proveedor: proveedor.strip,
                             referencia: referencia.to_s.strip.presence, nota: nota.to_s.strip.presence)
      end

      def bodega_existe
        errors.add(:bodega_id, "no existe o no la puede usar") if bodega_id.present? && bodega.nil?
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
