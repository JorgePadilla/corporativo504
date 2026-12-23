# Balance General (estado de situación financiera) a una fecha: activo, pasivo y patrimonio con todo lo contabilizado
# hasta ese día. Mientras el ejercicio no se cierra, la utilidad (o pérdida) de las cuentas 4, 5 y 6 aparece como
# "Resultado del ejercicio en curso" dentro del patrimonio; cuadra cuando Activo = Pasivo + Patrimonio + ese resultado.
#
#   bg = Contabilidad::BalanceGeneral.new(fecha: Date.new(2026, 12, 31), tienda: nil, nivel: nil)
#   bg.secciones             # => [Seccion(titulo: "Activo", tipo: "activo", filas: [Arbol::Fila], total:)] × 3
#   bg.resultado_en_curso    # utilidad de 4/5/6 aún no cerrada (negativa = pérdida)
#   bg.cuadra?
#
# tienda: solo las líneas de esa tienda; un balance por tienda puede no cuadrar (hay partidas de toda la empresa).
module Contabilidad
  class BalanceGeneral
    Seccion = Data.define(:titulo, :tipo, :filas, :total) do
      def totales = [ total ] # una columna, como las secciones del Estado de Resultados
    end

    SECCIONES = { "activo" => "Activo", "pasivo" => "Pasivo", "patrimonio" => "Patrimonio" }.freeze
    RESULTADOS = %w[ingreso costo gasto].freeze

    attr_reader :fecha, :tienda, :nivel

    def initialize(fecha:, tienda: nil, nivel: nil)
      @fecha = fecha
      @tienda = tienda
      @nivel = nivel
    end

    def secciones
      @secciones ||= SECCIONES.map do |tipo, titulo|
        total = (tipo == "activo" ? 1 : -1) * Arbol.neto_de([ tipo ], suma, cuentas)
        Seccion.new(titulo: titulo, tipo: tipo, filas: Arbol.filas([ tipo ], [ suma ], cuentas: cuentas, nivel: nivel), total: total)
      end
    end

    def total(tipo) = secciones.find { |seccion| seccion.tipo == tipo }.total
    def resultado_en_curso = -Arbol.neto_de(RESULTADOS, suma, cuentas)
    def total_activo = total("activo")
    def total_patrimonio = total("patrimonio") + resultado_en_curso
    def total_pasivo_y_patrimonio = total("pasivo") + total_patrimonio
    def diferencia = total_activo - total_pasivo_y_patrimonio
    def cuadra? = diferencia.zero?

    private
      def cuentas = @cuentas ||= CuentaContable.en_orden.to_a

      # Todo lo contabilizado hasta la fecha (inclusive): lo "anterior" al día siguiente.
      def suma = @suma ||= Saldos.new(desde: fecha.next_day, hasta: fecha.next_day, tienda: tienda).anteriores
  end
end
