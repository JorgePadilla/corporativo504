# Contabiliza una partida completa en un paso (la usan las partidas automáticas, la reversión y la apertura).
#
#   Contabilidad::Asiento.contabilizar!(
#     fecha: Date.new(2026, 12, 5), concepto: "Factura 000-001-01-00000123", tipo: "automatica",
#     origen: factura, evento: "emision", tienda: factura.tienda,
#     lineas: [ { cuenta: :caja, debe: 11_500 },                     # clave de enlace (CuentaEnlace.cuenta!)
#               { cuenta: "410101", haber: 10_000 },                # código del catálogo
#               { cuenta: cuenta_contable, haber: 1_500 } ])         # CuentaContable
#
# - Las líneas en cero se omiten; un monto negativo pasa al otro lado. Si no cuadra: Contabilidad::Descuadre (nunca
#   agrega una línea para cuadrarla).
# - Si el mes de la fecha está cerrado, la partida va al primer día del siguiente mes abierto, con fecha_origen y
#   "(extemporánea)" en el concepto.
# - Con origen + evento, la base no deja dos partidas: un segundo intento devuelve la que ya existe.
module Contabilidad
  class Asiento
    def self.contabilizar!(**) = new(**).contabilizar!

    def initialize(fecha:, concepto:, lineas:, tipo: "automatica", origen: nil, evento: nil, tienda: nil, sesion_caja: nil,
                   usuario: nil, revierte_partida: nil)
      @fecha = fecha
      @concepto = concepto
      @lineas = lineas
      @tipo = tipo.to_s
      @origen = origen
      @evento = evento&.to_s
      @tienda = tienda
      @sesion_caja = sesion_caja
      @usuario = usuario
      @revierte_partida = revierte_partida
    end

    def contabilizar!
      empresa = ActsAsTenant.current_tenant
      raise Error, "Sin empresa (tenant) no se contabiliza." unless empresa.is_a?(Empresa)
      raise Error, "La contabilidad de #{empresa.nombre_visible} no está activa." unless empresa.contabilidad_activa?

      existente = partida_del_origen
      return existente if existente

      lineas = lineas_resueltas
      debe = lineas.sum { |l| l[:debe_centavos] }
      haber = lineas.sum { |l| l[:haber_centavos] }
      raise Descuadre.new(debe: debe, haber: haber) unless debe == haber && debe.positive?

      fecha, fecha_origen = fecha_contable
      Partida.transaction do
        partida = Partida.create!(fecha: fecha, fecha_origen: fecha_origen, concepto: concepto(fecha_origen), tipo: @tipo,
                                  origen: @origen, evento: @evento, tienda: @tienda, sesion_caja: @sesion_caja,
                                  usuario: @usuario, revierte_partida: @revierte_partida, lineas_attributes: lineas)
        partida.contabilizar!
      end
    rescue ActiveRecord::RecordNotUnique
      partida_del_origen || raise
    end

    private
      def partida_del_origen
        return if @origen.nil?

        Partida.find_by(origen: @origen, evento: @evento)
      end

      def lineas_resueltas
        @lineas.filter_map do |linea|
          monto = linea[:debe].to_i - linea[:haber].to_i
          next if monto.zero?

          tienda = linea.fetch(:tienda, @tienda)
          { cuenta_contable: cuenta(linea.fetch(:cuenta), tienda), tienda: tienda,
            debe_centavos: [ monto, 0 ].max, haber_centavos: [ -monto, 0 ].max,
            descripcion: linea[:descripcion], cliente: linea[:cliente], proveedor: linea[:proveedor] }
        end
      end

      def cuenta(referencia, tienda)
        case referencia
        when CuentaContable then referencia
        when Symbol then CuentaEnlace.cuenta!(referencia, tienda: tienda)
        else CuentaContable.codigo!(referencia)
        end
      rescue CuentaEnlace::Faltante => error
        raise Error, error.message
      rescue ActiveRecord::RecordNotFound
        raise Error, "La cuenta #{referencia} no existe en el catálogo."
      end

      # [fecha de la partida, fecha_origen]: la del hecho si su mes está abierto; si no, el día 1 del siguiente abierto.
      def fecha_contable
        periodo = PeriodoContable.para!(@fecha)
        return [ @fecha, nil ] if periodo.estado_abierto?

        mes = @fecha.next_month.beginning_of_month
        mes = mes.next_month while PeriodoContable.para!(mes).estado_cerrado?
        [ mes, @fecha ]
      end

      def concepto(fecha_origen)
        fecha_origen ? "#{@concepto} (extemporánea, del #{I18n.l(fecha_origen)})" : @concepto
      end
  end
end
