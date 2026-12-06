# Traslado entre bodegas: un par traslado_salida (origen, -) y traslado_entrada (destino, +) en una sola
# transacción, con la misma referencia para encontrar las dos mitades en el kardex.
# No deja sacar más de lo que hay en la bodega de origen (vender sin stock sí se permite; trasladar no).
module Inventario
  class Traslado < Formulario
    attribute :bodega_origen_id, :integer
    attribute :bodega_destino_id, :integer

    attr_reader :referencia, :salida, :entrada

    validates :bodega_origen_id, :bodega_destino_id, presence: true
    validate :bodegas_validas, :existencia_suficiente

    def origen = @origen ||= bodega_permitida(bodega_origen_id)
    def destino = @destino ||= bodega_permitida(bodega_destino_id)

    def disponible_en_origen
      return 0 unless origen && producto

      Existencia.where(bodega: origen, producto: producto).pick(:cantidad_milesimas).to_i
    end

    private
      def registrar!
        @referencia = "TR-#{Time.current.strftime('%Y%m%d')}-#{SecureRandom.alphanumeric(5).upcase}"
        # SQLite serializa las escrituras: la existencia se vuelve a revisar dentro de la transacción.
        MovimientoInventario.transaction(requires_new: true) do # todo o nada, aunque se llame dentro de otra transacción
          raise Invalido unless existencia_suficiente_ahora?

          comunes = { referencia: referencia, nota: nota.to_s.strip.presence }
          @salida = kardex!(bodega: origen, tipo: :traslado_salida, cantidad_milesimas: -cantidad_milesimas, **comunes)
          @entrada = kardex!(bodega: destino, tipo: :traslado_entrada, cantidad_milesimas: cantidad_milesimas, **comunes)
        end
      end

      def bodegas_validas
        errors.add(:bodega_origen_id, "no existe o no la puede usar") if bodega_origen_id.present? && origen.nil?
        errors.add(:bodega_destino_id, "no existe o no la puede usar") if bodega_destino_id.present? && destino.nil?
        if origen && destino && origen == destino
          errors.add(:bodega_destino_id, "debe ser distinta de la bodega de origen")
        end
      end

      def existencia_suficiente
        return unless origen && producto && cantidad_milesimas&.positive?
        return if Inventario::Limites.cantidad_excedida?(cantidad_milesimas) # ya lo dice cantidad_positiva

        existencia_suficiente_ahora?
      end

      def existencia_suficiente_ahora?
        disponible = disponible_en_origen
        return true if cantidad_milesimas <= disponible

        errors.add(:cantidad, "es mayor que la existencia en #{origen.nombre} " \
                              "(#{Cantidad.formatear(disponible, unidad: producto.unidad)})")
        false
      end
  end
end
