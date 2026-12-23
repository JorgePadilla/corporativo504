# Estado de Resultados (NIIF para PYMES; Código de Comercio Art. 436): ingresos, costos y gastos del período, con dos
# columnas para comparar: el período anterior (el mes anterior si el rango es un mes completo; si no, el mismo número
# de días justo antes) y el acumulado del año hasta la fecha final. No cuenta la partida de cierre del ejercicio (tipo
# cierre), que deja las cuentas 4, 5 y 6 en cero el 31 de diciembre.
#
#   er = Contabilidad::EstadoResultados.new(desde: Date.new(2026, 12, 1), hasta: Date.new(2026, 12, 31), tienda: nil)
#   er.columnas                 # => [Columna(titulo, desde, hasta)] × 3: período, anterior, acumulado del año
#   er.secciones                # => [Seccion(titulo: "Ingresos", tipo: "ingreso", filas: [Arbol::Fila], totales: [..])] × 3
#   er.utilidad_bruta           # => [período, anterior, acumulado] = ingresos − costos
#   er.utilidad_neta            # => utilidad bruta − gastos (negativa = pérdida)
#
# tienda: solo las líneas de esa tienda (centro de costo). nivel: oculta las cuentas más profundas (los totales no cambian).
module Contabilidad
  class EstadoResultados
    Columna = Data.define(:titulo, :desde, :hasta)
    Seccion = Data.define(:titulo, :tipo, :filas, :totales)

    SECCIONES = { "ingreso" => "Ingresos", "costo" => "Costos", "gasto" => "Gastos" }.freeze
    EXCLUIDAS = %w[cierre].freeze

    attr_reader :desde, :hasta, :tienda, :nivel, :columnas

    def initialize(desde:, hasta:, tienda: nil, nivel: nil)
      @desde = desde
      @hasta = hasta
      @tienda = tienda
      @nivel = nivel
      @columnas = [ Columna.new(titulo: "Período", desde: desde, hasta: hasta), anterior, acumulado ]
    end

    def secciones
      @secciones ||= SECCIONES.map do |tipo, titulo|
        totales = sumas.map { |suma| signo(tipo) * Arbol.neto_de([ tipo ], suma, cuentas) }
        Seccion.new(titulo: titulo, tipo: tipo, filas: Arbol.filas([ tipo ], sumas, cuentas: cuentas, nivel: nivel), totales: totales)
      end
    end

    # Las secciones con solo la columna del período (el Libro de Inventarios y Balances muestra el ejercicio).
    def secciones_del_periodo
      secciones.map do |seccion|
        filas = seccion.filas.filter_map { |f| Arbol::Fila.new(cuenta: f.cuenta, montos: [ f.monto ]) if f.monto.nonzero? }
        Seccion.new(titulo: seccion.titulo, tipo: seccion.tipo, filas: filas, totales: [ seccion.totales.first ])
      end
    end

    def total(tipo) = secciones.find { |seccion| seccion.tipo == tipo }.totales
    def utilidad_bruta = columnas.each_index.map { |i| total("ingreso")[i] - total("costo")[i] }
    def utilidad_neta = columnas.each_index.map { |i| utilidad_bruta[i] - total("gasto")[i] }

    private
      def signo(tipo) = tipo == "ingreso" ? -1 : 1
      def cuentas = @cuentas ||= CuentaContable.en_orden.to_a

      def sumas
        @sumas ||= columnas.map { |c| Saldos.new(desde: c.desde, hasta: c.hasta, tienda: tienda, excluir_tipos: EXCLUIDAS).movimientos }
      end

      def anterior
        if desde == desde.beginning_of_month && hasta == desde.end_of_month
          mes = desde.prev_month
          Columna.new(titulo: "Mes anterior", desde: mes, hasta: mes.end_of_month)
        else
          dias = (hasta - desde).to_i + 1
          Columna.new(titulo: "Período anterior", desde: desde - dias, hasta: desde - 1)
        end
      end

      def acumulado
        inicio = [ hasta.beginning_of_year, ActsAsTenant.current_tenant&.contabilidad_desde ].compact.max
        Columna.new(titulo: "Acumulado #{hasta.year}", desde: [ inicio, hasta ].min, hasta: hasta)
      end
  end
end
