# Una fuente de partidas automáticas: un tipo de documento del POS (factura, recibo, cierre de caja, compra...) que el
# barrido (Contabilidad::Barrido) contabiliza. La contabilidad solo LEE lo que el POS ya guardó: nunca escribe dentro de
# la venta, así que si algo falla aquí, la caja sigue.
#
# Cada fuente define:
#   evento                  # "emision", "anulacion"... (origen + evento es único en partidas)
#   alcance                 # los documentos de la fuente desde la fecha de inicio (relation)
#   columna_fecha           # la columna que fecha el hecho (created_at, anulada_at, cerrada_at...)
#   asiento(origen)         # => { fecha:, concepto:, tienda:, sesion_caja:, lineas: [...], kardex: [MovimientoInventario] }
#
#   fuente = Contabilidad::Fuentes::VentaFacturada.new(empresa)
#   fuente.pendientes                 # documentos sin partida (ni omitidos), hasta hoy
#   fuente.pendientes(hasta: fecha)   # ... con el hecho hasta esa fecha (hora de Honduras)
#   fuente.contabilizar!(factura)     # => Partida (o nil si no lleva importe), en su propia transacción
#
# Inventario y costo de venta salen siempre del kardex (ValorKardex), nunca del costo de hoy: cada movimiento queda
# ligado a su partida en partidas_kardex (una sola vez). Las cuentas se piden por clave de enlace (CuentaEnlace).
module Contabilidad
  module Fuentes
    class Base
      OMITIDO = "Sin importe: no lleva partida".freeze
      MEDIOS = { "efectivo" => :caja, "tarjeta" => :tarjetas_por_liquidar, "transferencia" => :banco, "credito" => :clientes }.freeze
      ZONA = Reportes::Periodo::ZONA

      attr_reader :empresa

      def initialize(empresa)
        @empresa = empresa
      end

      def self.nombre = name.demodulize.underscore.humanize
      def nombre = self.class.nombre
      def origen_type = alcance.model.base_class.name
      def columna_fecha = :created_at
      def clave(origen) = [ origen_type, origen.id, evento ]

      def pendientes(hasta: nil)
        tabla = alcance.model.table_name
        relacion = alcance.where(columna_fecha => inicio..)
        relacion = relacion.where(columna_fecha => ...fin_del_dia(hasta)) if hasta
        relacion.where.not(id: Partida.where(origen_type: origen_type, evento: evento).select(:origen_id))
                .where.not(id: ErrorContabilizacion.where(origen_type: origen_type, evento: evento, mensaje: OMITIDO).select(:origen_id))
                .order("#{tabla}.id")
      end

      # Cada pendiente, en lotes por id (cada uno se procesa una vez por barrido aunque falle).
      def cada_pendiente(lote: 200)
        ultimo = 0
        loop do
          tabla = alcance.model.table_name
          origenes = pendientes.where("#{tabla}.id > ?", ultimo).limit(lote).to_a
          break if origenes.empty?

          origenes.each { |origen| yield origen }
          ultimo = origenes.last.id
        end
      end

      def contabilizar!(origen)
        Partida.transaction(requires_new: true) do
          datos = asiento(origen)
          kardex = datos.delete(:kardex) || []
          lineas = datos.fetch(:lineas).reject { |l| l[:debe].to_i - l[:haber].to_i == 0 }
          if lineas.empty?
            ligar_kardex!(nil, kardex)
            next omitir!(origen)
          end

          partida = Asiento.contabilizar!(**datos, lineas: lineas, tipo: "automatica", origen: origen, evento: evento)
          ligar_kardex!(partida, kardex)
          partida
        end
      end

      private
        def inicio = @inicio ||= Reportes::Periodo.dia(empresa.contabilidad_desde).begin
        def fin_del_dia(fecha) = Reportes::Periodo.dia(fecha).end
        def fecha_de(instante) = instante.in_time_zone(ZONA).to_date

        def omitir!(origen)
          error = ErrorContabilizacion.find_or_initialize_by(origen_type: origen_type, origen_id: origen.id, evento: evento)
          error.update!(mensaje: OMITIDO, resuelto_at: Time.current)
          nil
        end

        # Liga los movimientos a la partida (o a ninguna) con su valor y la tienda de su bodega.
        def ligar_kardex!(partida, movimientos)
          return if movimientos.empty?

          ahora = Time.current
          filas = movimientos.map do |m|
            { empresa_id: empresa.id, partida_id: partida&.id, movimiento_inventario_id: m.id,
              tienda_id: tienda_de_bodega(m.bodega_id), valor_centavos: ValorKardex.de(m), created_at: ahora }
          end
          PartidaKardex.insert_all!(filas)
        end

        def tienda_de_bodega(bodega_id)
          @tiendas_de_bodega ||= ::Bodega.pluck(:id, :tienda_id).to_h
          @tiendas_de_bodega.fetch(bodega_id) { @tiendas_de_bodega = ::Bodega.pluck(:id, :tienda_id).to_h; @tiendas_de_bodega.fetch(bodega_id) }
        end

        # Movimientos del kardex aún sin contabilizar (bloquea nada: la venta ya terminó).
        def kardex_sin_contabilizar
          ::MovimientoInventario.where(created_at: inicio..).where.not(id: PartidaKardex.select(:movimiento_inventario_id))
        end

        def kardex_de_referencia(referencia, tipos)
          kardex_sin_contabilizar.where(referencia: referencia, tipo: tipos, orden_consumo_id: nil).order(:id).to_a
        end

        # Inventario por tienda (el valor del kardex) contra una cuenta: salida de inventario (valor < 0) va al debe de la
        # contrapartida; entrada (> 0), al haber.
        def lineas_de_inventario(movimientos, contra:, descripcion: nil)
          por_tienda = movimientos.group_by { |m| tienda_de_bodega(m.bodega_id) }
                                  .transform_values { |ms| ms.sum { |m| ValorKardex.de(m) } }
          total = por_tienda.values.sum
          tiendas = ::Tienda.where(id: por_tienda.keys).index_by(&:id)
          lineas = por_tienda.map { |id, valor| { cuenta: :inventario, debe: valor, tienda: tiendas.fetch(id), descripcion: descripcion } }
          lineas << { cuenta: contra, haber: total, descripcion: descripcion } unless contra.nil?
          lineas
        end

        # Ventas y débito fiscal de un documento (factura, nota o recibo), al lado dado (:haber = venta).
        def lineas_de_venta(documento, lado)
          [ [ :ventas_15, documento.subtotal_g15_centavos ], [ :ventas_18, documento.subtotal_g18_centavos ],
            [ :ventas_exentas, documento.subtotal_exento_centavos ], [ :ventas_exoneradas, documento.subtotal_exonerado_centavos ],
            [ :isv_15, documento.isv15_centavos ], [ :isv_18, documento.isv18_centavos ] ]
            .map { |cuenta, monto| { cuenta: cuenta, lado => monto } }
        end

        def base_de(documento)
          documento.subtotal_exento_centavos + documento.subtotal_exonerado_centavos +
            documento.subtotal_g15_centavos + documento.subtotal_g18_centavos
        end

        def isv_de(documento) = documento.isv15_centavos + documento.isv18_centavos

        def lineas_de_pagos(pagos, lado, cliente: nil)
          pagos.group_by(&:forma).map do |forma, del_medio|
            { cuenta: MEDIOS.fetch(forma), lado => del_medio.sum(&:monto_centavos), cliente: (cliente if forma == "credito") }
          end
        end

        def invertir(lineas) = lineas.map { |l| l.merge(debe: l[:haber].to_i, haber: l[:debe].to_i) }

        # La sesión de caja a la que pertenece un hecho posterior (anulación): la del documento si seguía abierta en ese
        # momento; si ya había cerrado, ninguna (el cuadre guardado del turno no cambia).
        def sesion_al_momento(sesion, instante)
          sesion if sesion.cerrada_at.nil? || instante <= sesion.cerrada_at
        end
    end
  end
end
