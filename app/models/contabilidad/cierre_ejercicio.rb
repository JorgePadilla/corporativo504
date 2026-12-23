# Cierre del ejercicio (año calendario, como el ISR): lo hace el cierre de diciembre (Contabilidad::CierreMes), antes de
# numerar las partidas del mes.
#
#   cierre = Contabilidad::CierreEjercicio.new(periodo_diciembre, usuario:)
#   cierre.contabilizar!         # partida "cierre" del 31/12: cada cuenta 4, 5 y 6 (por tienda) a cero contra Resultado
#                                # del ejercicio; solo lo que tenga saldo (un segundo cierre, tras reabrir, cierra el resto)
#   cierre.preparar_borradores!  # borradores del 1 de enero: Resultado del ejercicio → Utilidades acumuladas, y la
#                                # reserva legal sugerida (Contabilidad::ReservaLegal). Los revisa y contabiliza el contador.
#
# Los borradores llevan de origen el periodo de diciembre (evento traslado_resultado / reserva_legal): si diciembre se
# reabre y se cierra de nuevo, un borrador se recalcula; uno ya contabilizado no se toca.
module Contabilidad
  class CierreEjercicio
    RESULTADOS = %w[ingreso costo gasto].freeze

    attr_reader :periodo, :usuario, :anio

    def initialize(periodo, usuario:)
      raise Error, "El ejercicio se cierra con el mes de diciembre." unless periodo.mes == 12

      @periodo = periodo
      @usuario = usuario
      @anio = periodo.anio
    end

    def fin = periodo.fecha_fin
    def inicio_siguiente = fin.next_day

    def contabilizar!
      saldos = saldos_de_resultados
      return nil if saldos.empty?

      tiendas = ::Tienda.where(id: saldos.map { _2 }.compact.uniq).index_by(&:id)
      cuentas = CuentaContable.where(id: saldos.map(&:first).uniq).index_by(&:id)
      lineas = saldos.map do |cuenta_id, tienda_id, neto|
        { cuenta: cuentas.fetch(cuenta_id), tienda: tiendas[tienda_id], haber: neto, descripcion: "Cierre" }
      end
      saldos.group_by { _2 }.each do |tienda_id, filas|
        lineas << { cuenta: :resultado_ejercicio, tienda: tiendas[tienda_id], debe: filas.sum(&:last), descripcion: "Resultado del ejercicio" }
      end
      Asiento.contabilizar!(fecha: fin, tipo: "cierre", usuario: usuario, lineas: lineas,
                            concepto: "Cierre del ejercicio #{anio}: ingresos, costos y gastos contra el resultado del ejercicio")
    end

    def preparar_borradores!
      traslado = resultado_por_tienda.flat_map do |tienda, monto|
        [ linea(:resultado_ejercicio, tienda, monto), linea(:utilidades_acumuladas, tienda, -monto) ]
      end
      borrador!(evento: "traslado_resultado", tipo: "cierre", lineas: traslado,
                concepto: "Traslado del resultado del ejercicio #{anio} a utilidades acumuladas")

      reserva = ReservaLegal.new(anio: anio)
      lineas = reserva.monto.positive? ? [ linea(:utilidades_acumuladas, nil, reserva.monto), linea(:reserva_legal, nil, -reserva.monto) ] : []
      borrador!(evento: "reserva_legal", tipo: "ajuste", lineas: lineas,
                concepto: "Reserva legal del ejercicio #{anio} (Código de Comercio Art. 32): #{reserva.explicacion}")
    end

    private
      # [cuenta_id, tienda_id, debe − haber] de las cuentas 4, 5 y 6 con saldo al 31 de diciembre.
      def saldos_de_resultados
        PartidaLinea.joins(:partida, :cuenta_contable).merge(Partida.contabilizadas.where(fecha: ..fin))
                    .where(cuentas_contables: { tipo: RESULTADOS })
                    .group(:cuenta_contable_id, :tienda_id)
                    .pluck(:cuenta_contable_id, :tienda_id, Arel.sql("SUM(partida_lineas.debe_centavos) - SUM(partida_lineas.haber_centavos)"))
                    .map { |cuenta_id, tienda_id, neto| [ cuenta_id, tienda_id, neto.to_i ] }
                    .reject { |*, neto| neto.zero? }
                    .sort_by { |cuenta_id, tienda_id, _| [ tienda_id.to_i, cuenta_id ] }
      end

      # Saldo acreedor (utilidad) de Resultado del ejercicio por tienda al 31 de diciembre, sin los ceros.
      def resultado_por_tienda
        filas = PartidaLinea.joins(:partida).merge(Partida.contabilizadas.where(fecha: ..fin))
                            .where(cuenta_contable_id: CuentaEnlace.where(clave: "resultado_ejercicio").select(:cuenta_contable_id))
                            .group(:tienda_id)
                            .pluck(:tienda_id, Arel.sql("SUM(partida_lineas.haber_centavos) - SUM(partida_lineas.debe_centavos)"))
        tiendas = ::Tienda.where(id: filas.map(&:first).compact).index_by(&:id)
        filas.filter_map { |tienda_id, monto| [ tiendas[tienda_id], monto.to_i ] unless monto.to_i.zero? }
      end

      # Línea de borrador: monto positivo va al debe, negativo al haber.
      def linea(clave, tienda, monto)
        { cuenta_contable_id: CuentaEnlace.cuenta!(clave, tienda: tienda).id, tienda_id: tienda&.id,
          debe_centavos: [ monto, 0 ].max, haber_centavos: [ -monto, 0 ].max }
      rescue CuentaEnlace::Faltante => error
        raise Error, error.message
      end

      def borrador!(evento:, tipo:, lineas:, concepto:)
        existente = Partida.find_by(origen: periodo, evento: evento)
        return existente if existente&.estado_contabilizada?

        if lineas.empty?
          existente&.destroy!
          return nil
        end

        partida = existente || Partida.new(origen: periodo, evento: evento)
        partida.lineas.delete_all if partida.persisted?
        partida.lineas.reset
        partida.update!(fecha: inicio_siguiente, tipo: tipo, concepto: concepto, usuario: usuario, lineas_attributes: lineas)
        partida
      end
  end
end
