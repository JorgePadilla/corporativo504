# Cierre del mes contable (Código de Comercio Art. 434: el Diario va en orden y sin huecos).
#
#   Contabilidad::CierreMes.new(periodo, usuario: Current.usuario).cerrar!     # => periodo cerrado
#   Contabilidad::CierreMes.new(periodo, usuario: admin).reabrir!(motivo: "Faltó la planilla")
#
# Cerrar:
#   1. El mes ya terminó y el anterior (desde el inicio de la contabilidad) está cerrado.
#   2. Corre el barrido; no quedan pendientes ni errores, ni borradores del mes, y la apertura está contabilizada.
#   3. Todo cuadra (Contabilidad::Conciliacion sin errores; la valuación es solo aviso).
#   4. Contabiliza el ajuste de valuación de cada tienda (el saldo de Inventario queda en el valor a costo promedio).
#   5. Numera las partidas del mes, correlativo por ejercicio sin huecos, en orden de fecha (la única vez que una partida
#      contabilizada cambia: numero de NULL a un valor, lo permite el trigger partidas_inmutables).
#   6. Guarda el cuadre en periodos_contables.conciliacion y cierra: nada más se contabiliza en el mes (trigger).
#   En diciembre, entre 4 y 5, cierra también el ejercicio (Contabilidad::CierreEjercicio: las cuentas 4, 5 y 6 contra
#   Resultado del ejercicio) y, ya cerrado el mes, deja en borrador del 1 de enero el traslado a utilidades acumuladas y
#   la reserva legal sugerida.
#
# Reabrir: solo el admin, con motivo, y solo el último mes cerrado. Los números ya dados no cambian; lo que se agregue
# se numera al cerrar de nuevo.
module Contabilidad
  class CierreMes
    attr_reader :periodo, :usuario, :empresa

    def initialize(periodo, usuario:, hoy: Reportes::Periodo.hoy)
      @periodo = periodo
      @usuario = usuario
      @empresa = periodo.empresa
      @hoy = hoy
    end

    # Lo que impide cerrar (lista vacía = se puede). Corre el barrido primero si barrer: true.
    def impedimentos(barrer: true)
      ActsAsTenant.with_tenant(empresa) do
        Barrido.run!(empresa) if barrer
        @conciliacion = Conciliacion.new(periodo)
        motivos = []
        motivos << "#{periodo.nombre} ya está cerrado." if periodo.estado_cerrado?
        motivos << "#{periodo.nombre} todavía no termina." if periodo.fecha_fin >= @hoy
        motivos << "Primero cierre #{anterior.nombre}." if anterior&.estado_abierto?
        motivos << "La contabilidad está pausada." unless empresa.contabilidad_activa?
        motivos << "Falta contabilizar la partida de apertura." unless Apertura.new(empresa).contabilizada
        borradores = Partida.estado_borrador.entre(periodo.fecha_inicio, periodo.fecha_fin).count
        motivos << "Hay #{borradores} #{borradores == 1 ? "borrador" : "borradores"} del mes sin contabilizar." if borradores.positive?
        @conciliacion.verificaciones.select(&:error?).each { |v| motivos << "No cuadra: #{v.titulo}." }
        motivos
      end
    end

    def cerrar!
      motivos = impedimentos
      raise Error, "No se puede cerrar #{periodo.nombre}: #{motivos.join(" ")}" if motivos.any?

      ActsAsTenant.with_tenant(empresa) do
        PeriodoContable.transaction do
          ajustar_valuacion!
          ejercicio&.contabilizar!
          numerar!
          cuadre = Conciliacion.new(periodo).verificaciones.map(&:para_guardar)
          periodo.update!(estado: "cerrado", cerrado_at: Time.current, cerrado_por: usuario,
                          conciliacion: { cerrado_at: Time.current.iso8601, verificaciones: cuadre })
          ejercicio&.preparar_borradores!
        end
      end
      periodo
    end

    def reabrir!(motivo:)
      motivo = motivo.to_s.squish
      ActsAsTenant.with_tenant(empresa) do
        raise Error, "Escriba el motivo para reabrir el mes." if motivo.blank?
        raise Error, "#{periodo.nombre} no está cerrado." unless periodo.estado_cerrado?
        raise Error, "Solo se reabre el último mes cerrado." if PeriodoContable.estado_cerrado.where("fecha_inicio > ?", periodo.fecha_inicio).exists?

        periodo.update!(estado: "abierto", reabierto_at: Time.current, reabierto_por: usuario, motivo_reapertura: motivo.truncate(250))
      end
      periodo
    end

    # El cierre del ejercicio que acompaña al de diciembre (nil en los demás meses).
    def ejercicio = @ejercicio ||= (CierreEjercicio.new(periodo, usuario: usuario) if periodo.mes == 12)

    private
      def anterior
        mes = periodo.fecha_inicio.prev_month
        return nil if mes < empresa.contabilidad_desde

        PeriodoContable.para!(mes)
      end

      def ajustar_valuacion!
        @conciliacion.tiendas.each do |tienda|
          diferencia = @conciliacion.valor_estimado(tienda) - @conciliacion.saldo_inventario(tienda)
          next if diferencia.zero?

          Asiento.contabilizar!(fecha: periodo.fecha_fin, tipo: "ajuste", tienda: tienda, usuario: usuario,
                                concepto: "Ajuste de valuación del inventario de #{tienda.nombre} · #{periodo.nombre}",
                                lineas: [ { cuenta: :inventario, debe: diferencia }, { cuenta: :ajuste_valuacion, haber: diferencia } ])
        end
      end

      def numerar!
        base = Partida.where(ejercicio: periodo.anio).maximum(:numero).to_i
        sql = <<~SQL
          UPDATE partidas SET numero = ? + n.fila
          FROM (SELECT id, ROW_NUMBER() OVER (ORDER BY fecha, contabilizada_at, id) AS fila FROM partidas
                WHERE empresa_id = ? AND estado = 'contabilizada' AND numero IS NULL AND fecha BETWEEN ? AND ?) AS n
          WHERE partidas.id = n.id
        SQL
        Partida.connection.exec_update(Partida.sanitize_sql([ sql, base, empresa.id, periodo.fecha_inicio, periodo.fecha_fin ]))
      end
  end
end
