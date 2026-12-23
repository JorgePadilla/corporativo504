# Partida de apertura: los saldos con los que arranca la contabilidad el día de inicio. El sistema calcula lo que sabe y
# el contador agrega lo demás (caja, bancos, activos, préstamos, capital) en el borrador; la diferencia va a "Ajustes de
# apertura". Se contabiliza como cualquier partida (y se corrige con una reversión).
#
#   apertura = Contabilidad::Apertura.new(empresa)
#   apertura.sugeridas            # => [{ cuenta:, tienda:, debe:, haber:, descripcion: }] lo calculado
#   apertura.borrador!(usuario:)  # crea o recalcula el borrador: cambia lo calculado, conserva lo que el contador agregó
#   apertura.contabilizada        # la partida de apertura vigente (contabilizada y sin revertir) o nil
#
# Lo calculado:
#   - Inventario de cada tienda al inicio = valor del kardex antes del inicio (cada movimiento a su costo). No depende de
#     lo que pase después; la diferencia con el valor a costo promedio la ajusta el primer cierre de mes (valuación).
#   - Caja chica de cada tienda = su saldo de hoy − sus movimientos desde el inicio (si ya existía).
#   - Recibos pendientes al inicio: su base en "ventas con recibo por facturar" y su ISV en "ISV de recibos por facturar".
module Contabilidad
  class Apertura
    CALCULADO = "Saldo calculado: ".freeze
    DIFERENCIA = "Diferencia de apertura".freeze

    attr_reader :empresa

    def initialize(empresa)
      @empresa = empresa
    end

    def fecha = empresa.contabilidad_desde

    def borrador = Partida.tipo_apertura.estado_borrador.order(:id).last

    def contabilizada
      revertidas = Partida.where.not(revierte_partida_id: nil).select(:revierte_partida_id)
      Partida.tipo_apertura.estado_contabilizada.where.not(id: revertidas).order(:id).last
    end

    def sugeridas
      inventario + caja_chica + recibos_pendientes
    end

    def borrador!(usuario:)
      raise Error, "La apertura ya está contabilizada: corríjala con una reversión." if contabilizada

      Partida.transaction do
        partida = borrador || Partida.new(tipo: "apertura", fecha: fecha, concepto: "Partida de apertura al #{I18n.l(fecha)}", usuario: usuario)
        partida.lineas.each { |l| l.mark_for_destruction if calculada?(l) }
        sugeridas.each do |s|
          partida.lineas.build(cuenta_contable: cuenta(s[:cuenta], s[:tienda]), tienda: s[:tienda], descripcion: s[:descripcion],
                               debe_centavos: [ s[:monto], 0 ].max, haber_centavos: [ -s[:monto], 0 ].max)
        end
        vigentes = partida.lineas.reject(&:marked_for_destruction?)
        diferencia = vigentes.sum(&:debe_centavos) - vigentes.sum(&:haber_centavos)
        if diferencia.nonzero?
          partida.lineas.build(cuenta_contable: cuenta(:apertura, nil), descripcion: DIFERENCIA,
                               debe_centavos: [ -diferencia, 0 ].max, haber_centavos: [ diferencia, 0 ].max)
        end
        partida.save!
        partida.lineas.reload
        partida
      end
    end

    private
      def inicio = @inicio ||= Reportes::Periodo.dia(fecha).begin

      def calculada?(linea) = linea.descripcion.to_s.start_with?(CALCULADO) || linea.descripcion == DIFERENCIA

      def cuenta(clave, tienda) = CuentaEnlace.cuenta!(clave, tienda: tienda)

      # monto: positivo al debe, negativo al haber.
      def sugerida(clave, tienda, monto, texto) = { cuenta: clave, tienda: tienda, monto: monto, descripcion: "#{CALCULADO}#{texto}" }

      def inventario
        ::Tienda.order(:establecimiento).filter_map do |tienda|
          bodegas = ::Bodega.where(tienda_id: tienda.id)
          valor = ValorKardex.suma(::MovimientoInventario.where(bodega_id: bodegas.select(:id), created_at: ...inicio))
          sugerida(:inventario, tienda, valor, "inventario de #{tienda.nombre}") if valor.nonzero?
        end
      end

      def caja_chica
        ::CajaChica.where(created_at: ...inicio).includes(:tienda).filter_map do |caja|
          despues = ::MovimientoCajaChica.where(caja_chica_id: caja.id, created_at: inicio..)
          movido = despues.where(tipo: "reposicion").sum(:monto_centavos) - despues.where(tipo: "gasto").sum(:monto_centavos) +
                   despues.where(tipo: "ajuste").sum(:monto_centavos)
          saldo = caja.saldo_centavos - movido
          sugerida(:caja_chica, caja.tienda, saldo, "caja chica de #{caja.tienda.nombre}") if saldo.nonzero?
        end
      end

      def recibos_pendientes
        facturados = ::Pago.joins(:factura).where.not(recibo_id: nil).where(facturas: { created_at: ...inicio })
                           .where("facturas.anulada_at IS NULL OR facturas.anulada_at >= ?", inicio).select(:recibo_id)
        pendientes = ::Recibo.where(created_at: ...inicio).where("recibos.anulado_at IS NULL OR recibos.anulado_at >= ?", inicio)
                             .where.not(id: facturados).includes(:tienda).to_a
        pendientes.group_by(&:tienda).flat_map do |tienda, recibos|
          base = recibos.sum { |r| r.total_centavos - r.isv_centavos }
          [ sugerida(:ventas_por_facturar, tienda, -base, "recibos pendientes de #{tienda.nombre}"),
            sugerida(:isv_por_facturar, tienda, -recibos.sum(&:isv_centavos), "ISV de recibos pendientes de #{tienda.nombre}") ]
        end.reject { |s| s[:monto].zero? }
      end
  end
end
