# Libro de Inventarios y Balances (Código de Comercio Art. 430 y 436) a una fecha de corte: el inventario valorizado de
# cada tienda (producto, cantidad y valor a costo promedio), el Balance General y el Estado de Resultados del ejercicio.
#
#   libro = Contabilidad::LibroInventarios.new(fecha: Date.new(2026, 12, 31))
#   libro.inventarios     # => [Inventario(tienda, lineas: [Linea(producto, cantidad_milesimas, valor)], total, saldo_libros)]
#   libro.balance         # Contabilidad::BalanceGeneral a la fecha
#   libro.resultados      # Contabilidad::EstadoResultados del 1 de enero (o el inicio de la contabilidad) a la fecha
#
# Cantidad al corte = existencia de hoy − lo que el kardex movió después del corte. Valor = existencia de hoy × costo
# promedio de hoy − el valor de esos movimientos: el mismo cálculo que el ajuste de valuación del cierre de mes, así que
# en un mes cerrado el total de cada tienda es igual al saldo de Inventario en libros. El total se redondea una vez
# (como Producto.valor_en); la diferencia con la suma de las líneas redondeadas se muestra como redondeo.
module Contabilidad
  class LibroInventarios
    Linea = Data.define(:producto, :cantidad_milesimas, :valor) do
      def costo_unitario = cantidad_milesimas.zero? ? 0 : Rational(valor * Cantidad::ESCALA, cantidad_milesimas).round(half: :up)
    end

    Inventario = Data.define(:tienda, :lineas, :total, :saldo_libros) do
      def redondeo = total - lineas.sum(&:valor)
      def diferencia = total - saldo_libros
      def cuadra? = diferencia.zero?
    end

    attr_reader :fecha

    def initialize(fecha:)
      @fecha = fecha
    end

    def inventarios = @inventarios ||= ::Tienda.order(:establecimiento).map { |tienda| inventario(tienda) }
    def total_inventario = inventarios.sum(&:total)
    def balance = @balance ||= BalanceGeneral.new(fecha: fecha)

    def resultados
      @resultados ||= EstadoResultados.new(desde: inicio_ejercicio, hasta: fecha)
    end

    def inicio_ejercicio = [ fecha.beginning_of_year, ActsAsTenant.current_tenant&.contabilidad_desde ].compact.max.then { |d| [ d, fecha ].min }

    private
      def corte = @corte ||= Reportes::Periodo.dia(fecha).end

      def inventario(tienda)
        bodegas = ::Bodega.where(tienda_id: tienda.id).select(:id)
        hoy = ::Existencia.where(bodega_id: bodegas).joins(:producto).group(:producto_id)
                          .pluck(:producto_id, Arel.sql("SUM(existencias.cantidad_milesimas)"),
                                 Arel.sql("SUM(existencias.cantidad_milesimas * productos.costo_centavos)"))
                          .to_h { |id, cantidad, valor| [ id, [ cantidad.to_i, valor.to_i ] ] }
        despues = ::MovimientoInventario.where(bodega_id: bodegas, created_at: corte..).group(:producto_id)
                                        .pluck(:producto_id, Arel.sql("SUM(movimientos_inventario.cantidad_milesimas)"), Arel.sql("SUM(#{ValorKardex::SQL})"))
                                        .to_h { |id, cantidad, valor| [ id, [ cantidad.to_i, valor.to_i ] ] }
        productos = ::Producto.where(id: hoy.keys | despues.keys).index_by(&:id)
        lineas = (hoy.keys | despues.keys).filter_map do |id|
          cantidad_hoy, valor_hoy = hoy.fetch(id, [ 0, 0 ])
          cantidad_despues, valor_despues = despues.fetch(id, [ 0, 0 ])
          cantidad = cantidad_hoy - cantidad_despues
          valor = Rational(valor_hoy, Cantidad::ESCALA).round(half: :up) - valor_despues
          Linea.new(producto: productos.fetch(id), cantidad_milesimas: cantidad, valor: valor) if cantidad.nonzero? || valor.nonzero?
        end.sort_by { |linea| [ linea.producto.nombre, linea.producto.codigo ] }

        total = Rational(hoy.values.sum(&:last), Cantidad::ESCALA).round(half: :up) - despues.values.sum(&:last)
        Inventario.new(tienda: tienda, lineas: lineas, total: total, saldo_libros: saldo_inventario(tienda))
      end

      def saldo_inventario(tienda)
        PartidaLinea.joins(:partida).merge(Partida.contabilizadas.where(fecha: ..fecha))
                    .where(cuenta_contable_id: CuentaEnlace.where(clave: "inventario").select(:cuenta_contable_id), tienda_id: tienda.id)
                    .pick(Arel.sql("COALESCE(SUM(partida_lineas.debe_centavos - partida_lineas.haber_centavos), 0)")).to_i
      end
  end
end
