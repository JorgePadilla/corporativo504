# Frente consumo (clínica): registro de una orden de consumo con varias líneas.
#
#   registro = OrdenConsumo.registrar!(bodega:, usuario: Current.usuario, nota: "Limpiezas de la semana",
#                                      lineas: [ { producto: guantes, cantidad_milesimas: 2_000 }, ... ])
#   registro.orden        # OrdenConsumo guardada, numero = máximo de la empresa + 1
#   registro.resultados   # un Inventario::Kardex::Resultado por línea (movimiento `consumo` negativo, existencia)
#
# Todo en una sola transacción: si una línea falla, no queda ni la orden ni ningún movimiento. El número se calcula
# dentro de la transacción (SQLite la abre con BEGIN IMMEDIATE: las escrituras van en fila); el índice único
# (empresa_id, numero) es la red de seguridad: si choca, se reintenta una vez con el número nuevo.
# Las cantidades van positivas (lo que se gastó); el kardex las registra con signo negativo, al costo promedio.
#
# orden.referencia => "OC-000042" (la referencia de sus movimientos en el kardex)
# orden.costo_total_centavos => Σ |cantidad| × costo_unit / 1000, un solo redondeo medio hacia arriba
module OrdenConsumo::Registro
  extend ActiveSupport::Concern

  FORMATO_REFERENCIA = "OC-%06d".freeze
  INTENTOS = 2

  Registrado = Data.define(:orden, :resultados)

  included do
    scope :recientes, -> { order(numero: :desc) }
  end

  class_methods do
    def registrar!(bodega:, usuario:, nota:, lineas:)
      raise ArgumentError, "La orden de consumo necesita al menos una línea" if lineas.blank?
      tenant = ActsAsTenant.current_tenant
      raise ArgumentError, "La bodega no es de la empresa activa" if tenant && bodega.empresa_id != tenant.id

      intento = 0
      begin
        intento += 1
        transaction(requires_new: true) do # todo o nada, aunque se llame dentro de otra transacción
          orden = create!(empresa_id: bodega.empresa_id, bodega: bodega, usuario: usuario, nota: nota,
                          numero: siguiente_numero(bodega.empresa_id))
          resultados = lineas.map do |linea|
            Inventario::Kardex.registrar!(bodega: bodega, producto: linea.fetch(:producto), tipo: :consumo,
                                          cantidad_milesimas: -linea.fetch(:cantidad_milesimas),
                                          referencia: orden.referencia, usuario: usuario, nota: nota,
                                          orden_consumo: orden)
          end
          Registrado.new(orden: orden, resultados: resultados)
        end
      rescue ActiveRecord::RecordNotUnique => error
        retry if intento < INTENTOS && numero_repetido?(error)
        raise
      rescue ActiveRecord::RecordInvalid => error
        retry if intento < INTENTOS && error.record.is_a?(OrdenConsumo) && error.record.errors.of_kind?(:numero, :taken)
        raise
      end
    end

    # Costo de varias órdenes de una vez: { orden_id => [líneas, centavos] } (las que no tienen líneas no aparecen).
    # Se suma en Ruby (Integer sin tope) y se redondea una vez por orden, igual que el detalle.
    def resumen_de_costos(ordenes)
      MovimientoInventario.where(orden_consumo_id: ordenes.map(&:id))
                          .pluck(:orden_consumo_id, :cantidad_milesimas, :costo_unit_centavos)
                          .group_by(&:first)
                          .transform_values do |filas|
                            [ filas.size, OrdenConsumo.centavos_de(filas.sum { |_, cantidad, costo| cantidad.abs * costo }) ]
                          end
    end

    # milésimas × centavos → centavos, redondeo medio hacia arriba (como Producto.valor_en).
    def centavos_de(milesimas_por_centavo) = Rational(milesimas_por_centavo, Cantidad::ESCALA).round(half: :up)

    private
      def siguiente_numero(empresa_id) = where(empresa_id: empresa_id).maximum(:numero).to_i + 1

      def numero_repetido?(error) = error.message.include?("ordenes_consumo")
  end

  def referencia = format(FORMATO_REFERENCIA, numero)

  def costo_total_centavos
    OrdenConsumo.centavos_de(movimientos.sum { |movimiento| movimiento.cantidad_milesimas.abs * movimiento.costo_unit_centavos })
  end
end
