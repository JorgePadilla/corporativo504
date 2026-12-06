# Orden de consumo interno: los insumos que se gastan en la empresa sin venderse (guantes, mascarillas, resina de una
# clínica). Un encabezado (bodega y motivo obligatorio) y varias líneas (producto y cantidad); se registra todo junto
# con OrdenConsumo.registrar! (una transacción, un movimiento `consumo` por línea al costo promedio).
#
#   consumo = Inventario::Consumo.new(bodegas: policy_scope(Bodega), usuario: Current.usuario,
#                                     bodega_id: "3", nota: "Limpiezas de la semana",
#                                     lineas: [ { producto_id: "7", cantidad: "2" }, { producto_id: "", cantidad: "" } ])
#   consumo.guardar          # => true / false (errores del encabezado en consumo.errors; los de cada fila en linea.errors)
#   consumo.orden            # OrdenConsumo guardada
#   consumo.avisos_de_stock  # productos que quedaron en negativo o bajo el mínimo en la bodega
#
# Las filas vacías se ignoran; hace falta al menos una con datos. Igual que al vender, el stock puede quedar en
# negativo: se registra y se avisa.
module Inventario
  class Consumo
    include ActiveModel::Model
    include ActiveModel::Attributes

    MAXIMO_LINEAS = 100
    MAXIMO_NOTA = 500

    Aviso = Data.define(:producto, :cantidad_milesimas, :estado) do
      def negativo? = cantidad_milesimas.negative?
    end

    attribute :bodega_id, :string
    attribute :nota, :string

    attr_reader :bodegas, :usuario, :lineas, :orden, :resultados

    validates :bodega_id, presence: true
    validates :nota, presence: true, length: { maximum: MAXIMO_NOTA }
    validate :bodega_existe, :lineas_validas

    # bodegas: las que la membresía puede ver (policy_scope(Bodega)); solo se usan las activas.
    # lineas: lista de { producto_id:, cantidad: } (texto, como llega del formulario).
    def initialize(bodegas:, usuario:, lineas: [], **atributos)
      @bodegas = bodegas.activas
      @usuario = usuario
      @lineas = Array(lineas).map { |linea| ConsumoLinea.new(producto_id: linea[:producto_id], cantidad: linea[:cantidad]) }
      super(**atributos)
    end

    def bodega
      return @bodega if defined?(@bodega)

      id = bodega_id.to_s.strip
      @bodega = id.match?(/\A\d{1,18}\z/) ? bodegas.find_by(id: id) : nil
    end

    def lineas_con_datos = lineas.reject(&:vacia?)

    # Filas para volver a pintar el formulario: las que traían datos (con sus errores), o una vacía.
    def filas = lineas_con_datos.presence || [ ConsumoLinea.new ]

    def lineas_con_error? = lineas_con_datos.any? { |linea| linea.errors.any? }

    def guardar
      return false unless valid?

      registro = OrdenConsumo.registrar!(
        bodega: bodega, usuario: usuario, nota: nota.strip,
        lineas: lineas_con_datos.map { |linea| { producto: linea.producto, cantidad_milesimas: linea.cantidad_milesimas } }
      )
      @orden = registro.orden
      @resultados = registro.resultados
      true
    rescue ActiveRecord::RecordInvalid, ArgumentError => error
      # Respaldo: bodega desactivada o producto convertido en servicio mientras se llenaba el formulario.
      errors.add(:base, error.message)
      false
    rescue ActiveModel::RangeError
      errors.add(:base, "Un número es demasiado grande para guardarse")
      false
    end

    # ¿Lo enviado es la orden ya guardada? (misma bodega, motivo y pares producto/cantidad). Para el doble envío.
    def misma_orden?(orden)
      return false unless bodega && orden.bodega_id == bodega.id && orden.nota == nota.to_s.strip

      enviado = lineas_con_datos.map { |linea| [ linea.producto_id.to_s.strip, linea.cantidad_milesimas ] }
      guardado = orden.movimientos.map { |movimiento| [ movimiento.producto_id.to_s, -movimiento.cantidad_milesimas ] }
      enviado.sort_by(&:to_s) == guardado.sort_by(&:to_s)
    end

    # Después de guardar: un aviso por producto que quedó en negativo o en/bajo su mínimo en la bodega.
    def avisos_de_stock
      return [] unless resultados

      resultados.filter_map do |resultado|
        producto = resultado.movimiento.producto
        cantidad = resultado.existencia.cantidad_milesimas
        estado = Existencia::Stock.estado(cantidad, producto.stock_minimo_milesimas)
        Aviso.new(producto: producto, cantidad_milesimas: cantidad, estado: estado) unless estado == :disponible
      end
    end

    private
      def bodega_existe
        errors.add(:bodega_id, "no existe, está inactiva o no la puede usar") if bodega_id.present? && bodega.nil?
      end

      def lineas_validas
        con_datos = lineas_con_datos
        if con_datos.empty?
          errors.add(:base, "Agregue al menos una línea con producto y cantidad")
        elsif con_datos.size > MAXIMO_LINEAS
          errors.add(:base, "Una orden admite hasta #{MAXIMO_LINEAS} líneas; divídala en varias órdenes")
        else
          precargar_productos(con_datos)
          con_datos.each(&:validate)
          marcar_repetidos(con_datos)
          errors.add(:base, "Revise las líneas marcadas") if lineas_con_error?
        end
      end

      # Una consulta para todas las filas (no una por fila).
      def precargar_productos(con_datos)
        ids = con_datos.map { |linea| linea.producto_id.to_s.strip }.grep(/\A\d{1,18}\z/)
        encontrados = Producto.activos.where(id: ids).index_by { |producto| producto.id.to_s }
        con_datos.each { |linea| linea.producto = encontrados[linea.producto_id.to_s.strip] }
      end

      def marcar_repetidos(con_datos)
        vistos = {}
        con_datos.each do |linea|
          next unless linea.producto

          if vistos[linea.producto.id]
            linea.errors.add(:producto_id, "ya está en otra línea: sume las cantidades en una sola")
          else
            vistos[linea.producto.id] = true
          end
        end
      end
  end
end
