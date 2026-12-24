# Reporte administrativo (para el dueño): ventas sin ISV, costo de lo vendido, utilidad, margen, descuentos y gastos
# de caja chica del periodo, en hora de Honduras. HTML, Excel y PDF. Montos en centavos INTEGER; nada pasa por float.
#
#   rep = Reportes::Administrativo.new(rango: Reportes::Periodo.mes(fecha), tiendas: tiendas, categoria: "Llantas")
#   rep.resumen.venta / .costo / .utilidad / .descuento   # Cifras del periodo
#   rep.gastos_caja_chica                                  # gastos de caja chica de las tiendas (no se filtran por categoría)
#   rep.utilidad_despues_de_gastos
#   rep.por_dia / rep.por_producto / rep.por_categoria / rep.por_vendedor
#   rep.bajo_costo                                         # líneas vendidas bajo costo
#   rep.descuentos                                         # total, con autorización (PIN) y quién autorizó
#   rep.nombre_usuario(id)                                 # vendedor o quien autorizó
#
# Qué es venta (docs/DECISIONES.md, reporte administrativo):
# - Facturas 01 emitidas y recibos sin CAI no anulados, por la fecha en que se emitieron. Una factura que salió de un
#   recibo (lleva un pago con recibo_id) NO cuenta: la venta ya contó con el recibo. Así nada se cuenta dos veces.
# - Las notas de crédito 06 emitidas restan venta, costo y descuento, en su fecha, al vendedor de la factura original.
# - Las facturas y notas anuladas y los recibos anulados no cuentan.
# - Venta = base sin ISV (el ISV es del SAR). La base de cada documento (sus subtotales por tarifa) se reparte entre
#   sus líneas de esa tarifa en proporción a su total, con el residuo a las de mayor fracción: la suma por producto,
#   por día o por vendedor da exacto el total de los documentos.
# - Costo = costo unitario guardado al vender × cantidad (en los servicios, el costo de los insumos de su receta).
# - Descuento = el de la línea llevado a base sin ISV (descuento × base de la línea / total de la línea).
#
# Necesita el tenant fijado.
module Reportes
  class Administrativo
    SIN_CATEGORIA = "Sin categoría"
    TOPE_BAJO_COSTO = 200

    Cifras = Data.define(:venta, :costo, :descuento, :unidades_milesimas) do
      def self.cero = new(0, 0, 0, 0)

      def utilidad = venta - costo
      def +(otra) = self.class.new(venta + otra.venta, costo + otra.costo, descuento + otra.descuento,
                                   unidades_milesimas + otra.unidades_milesimas)
      # Margen sobre la venta sin ISV, en décimas de punto (375 = 37.5 %); nil sin venta.
      def margen_decimas = venta.zero? ? nil : Rational(utilidad * 1_000, venta).round(half: :up)
      # Qué parte de la ganancia antes de descuentos se fue en descuentos, en décimas de punto.
      def descuento_sobre_ganancia_decimas
        base = utilidad + descuento
        base.positive? ? Rational(descuento * 1_000, base).round(half: :up) : nil
      end
    end

    # Una línea vendida (o devuelta: signo -1) con su parte de la base.
    Linea = Data.define(:fecha, :tienda_id, :usuario_id, :producto_id, :descripcion, :categoria, :documento,
                        :documento_tipo, :documento_id, :venta, :costo, :descuento, :unidades_milesimas, :autorizado_por_id) do
      def cifras = Cifras.new(venta, costo, descuento, unidades_milesimas)
      def perdida = costo - venta
    end

    Fila = Data.define(:clave, :nombre, :cifras, :documentos) do
      delegate :venta, :costo, :utilidad, :descuento, :margen_decimas, :unidades_milesimas, to: :cifras
    end

    Descuentos = Data.define(:total, :documentos_con_descuento, :autorizados, :por_autorizador, :sobre_ganancia_decimas)

    attr_reader :rango, :tiendas, :categoria

    def initialize(rango:, tiendas:, categoria: nil)
      @rango = rango
      @tiendas = tiendas
      @categoria = categoria.presence
    end

    def fechas = Periodo.fechas(rango)

    def resumen = @resumen ||= suma(lineas)

    # Gastos de caja chica del periodo en las tiendas (los ajustes y reposiciones no son gasto).
    def gastos_caja_chica
      @gastos_caja_chica ||= MovimientoCajaChica.tipo_gasto
                                                .where(caja_chica_id: CajaChica.where(tienda_id: tiendas).select(:id),
                                                       created_at: rango)
                                                .sum(:monto_centavos)
    end

    def gastos_por_categoria
      @gastos_por_categoria ||= MovimientoCajaChica.tipo_gasto
                                                   .where(caja_chica_id: CajaChica.where(tienda_id: tiendas).select(:id),
                                                          created_at: rango)
                                                   .group(:categoria).order(:categoria).sum(:monto_centavos)
    end

    def utilidad_despues_de_gastos = resumen.utilidad - gastos_caja_chica

    def documentos = @documentos ||= lineas.map { |l| [ l.documento_tipo, l.documento_id ] }.uniq.size

    def por_dia
      @por_dia ||= begin
        grupos = lineas.group_by(&:fecha)
        fechas.map { |dia| fila(dia, dia, grupos.fetch(dia, [])) }
      end
    end

    def por_producto
      @por_producto ||= agrupar(lineas) { |l| l.producto_id || "libre:#{l.descripcion}" }
                          .map { |clave, ls| fila(clave, ls.first.descripcion, ls) }
                          .sort_by { |f| [ -f.utilidad, f.nombre ] }
    end

    def por_categoria
      @por_categoria ||= agrupar(lineas, &:categoria).map { |clave, ls| fila(clave, clave, ls) }
                                                    .sort_by { |f| [ -f.utilidad, f.nombre ] }
    end

    def por_vendedor
      @por_vendedor ||= begin
        agrupar(lineas, &:usuario_id).map { |id, ls| fila(id, nombre_usuario(id), ls) }
                                     .sort_by { |f| [ -f.venta, f.nombre ] }
      end
    end

    # Líneas vendidas bajo costo (venta sin ISV menor que su costo), la mayor pérdida primero.
    def bajo_costo
      @bajo_costo ||= lineas.select { |l| l.venta.positive? && l.perdida.positive? }.sort_by { |l| [ -l.perdida, l.fecha ] }
    end

    # Nombre de un vendedor o de quien autorizó un descuento.
    def nombre_usuario(id) = nombres_usuarios.fetch(id, "—")

    def descuentos
      @descuentos ||= begin
        con_descuento = lineas.select { |l| l.descuento.positive? }
        documentos_con = con_descuento.map { |l| [ l.documento_tipo, l.documento_id ] }.uniq
        autorizados = con_descuento.select(&:autorizado_por_id)
        por_autorizador = autorizados.group_by(&:autorizado_por_id).map do |id, ls|
          { nombre: nombre_usuario(id), documentos: ls.map { |l| [ l.documento_tipo, l.documento_id ] }.uniq.size,
            descuento: ls.sum(&:descuento) }
        end.sort_by { |a| -a[:descuento] }
        Descuentos.new(total: resumen.descuento, documentos_con_descuento: documentos_con.size,
                       autorizados: autorizados.map { |l| [ l.documento_tipo, l.documento_id ] }.uniq.size,
                       por_autorizador: por_autorizador, sobre_ganancia_decimas: resumen.descuento_sobre_ganancia_decimas)
      end
    end

    def categorias_disponibles
      Producto.where.not(categoria: [ nil, "" ]).distinct.order(:categoria).pluck(:categoria)
    end

    def lineas
      @lineas ||= begin
        todas = lineas_de_facturas + lineas_de_notas + lineas_de_recibos
        categoria ? todas.select { |l| l.categoria == categoria } : todas
      end
    end

    private
      COLUMNAS_DOC = %i[id tienda_id usuario_id created_at numero subtotal_exento_centavos subtotal_exonerado_centavos
                        subtotal_g15_centavos subtotal_g18_centavos].freeze
      COLUMNAS_ITEM = %i[id producto_id descripcion tipo_isv cantidad_milesimas costo_unit_centavos descuento_centavos
                         total_centavos].freeze
      BASE_POR_TIPO = { "exento" => :subtotal_exento_centavos, "exonerado" => :subtotal_exonerado_centavos,
                        "g15" => :subtotal_g15_centavos, "g18" => :subtotal_g18_centavos }.freeze

      def suma(ls) = ls.sum(Cifras.cero, &:cifras)

      def agrupar(ls, &) = ls.group_by(&)

      def fila(clave, nombre, ls)
        Fila.new(clave: clave, nombre: nombre, cifras: suma(ls),
                 documentos: ls.map { |l| [ l.documento_tipo, l.documento_id ] }.uniq.size)
      end

      def facturas_del_periodo = Factura.where(tienda_id: tiendas, created_at: rango).emitida

      def lineas_de_facturas
        facturas = facturas_del_periodo.where(tipo_documento: "01")
                                       .where.not(id: Pago.where.not(recibo_id: nil).where.not(factura_id: nil).select(:factura_id))
        autorizado = AutorizacionDescuento.where(factura_id: facturas.select(:id)).pluck(:factura_id, :autorizado_por_id).to_h
        lineas_de(facturas, FacturaItem, :factura_id, "Factura") do |doc|
          { usuario_id: doc[:usuario_id], signo: 1, autorizado_por_id: autorizado[doc[:id]] }
        end
      end

      # Notas de crédito: restan, al vendedor de la factura que devuelven.
      def lineas_de_notas
        notas = facturas_del_periodo.where(tipo_documento: "06")
        vendedor = Factura.where(id: notas.select(:factura_referencia_id)).pluck(:id, :usuario_id).to_h
        referencia = notas.pluck(:id, :factura_referencia_id).to_h
        lineas_de(notas, FacturaItem, :factura_id, "Nota de crédito") do |doc|
          { usuario_id: vendedor.fetch(referencia[doc[:id]], doc[:usuario_id]), signo: -1, autorizado_por_id: nil }
        end
      end

      def lineas_de_recibos
        recibos = Recibo.where(tienda_id: tiendas, created_at: rango).where.not(estado: "anulado")
        lineas_de(recibos, ReciboItem, :recibo_id, "Recibo", numero: :referencia) do |doc|
          { usuario_id: doc[:usuario_id], signo: 1, autorizado_por_id: doc[:descuento_autorizado_por_id] }
        end
      end

      # Arma las líneas de una relación de documentos (facturas, notas o recibos) con dos consultas.
      def lineas_de(relacion, modelo_item, llave, tipo, numero: :numero)
        columnas = COLUMNAS_DOC.map { |c| c == :numero ? numero : c }
        columnas += [ :descuento_autorizado_por_id ] if relacion.klass == Recibo
        docs = relacion.pluck(*columnas).map { |valores| columnas.zip(valores).to_h.tap { |d| d[:numero] = d.delete(numero) } }
        return [] if docs.empty?

        items = modelo_item.where(llave => docs.map { |d| d[:id] }).order(:id).pluck(llave, *COLUMNAS_ITEM)
                           .map { |doc_id, *valores| [ doc_id, COLUMNAS_ITEM.zip(valores).to_h ] }
                           .group_by(&:first).transform_values { |pares| pares.map(&:last) }
        productos = productos_de(items.values.flatten.filter_map { |i| i[:producto_id] }.uniq)

        docs.flat_map do |doc|
          extra = yield(doc)
          lineas_del_documento(doc, items.fetch(doc[:id], []), productos, tipo, extra)
        end
      end

      def lineas_del_documento(doc, items, productos, tipo, extra)
        bases = repartir_bases(doc, items)
        fecha = doc[:created_at].in_time_zone(Periodo::ZONA).to_date
        signo = extra[:signo]
        items.map do |item|
          base = bases.fetch(item[:id])
          producto = productos[item[:producto_id]]
          Linea.new(
            fecha: fecha, tienda_id: doc[:tienda_id], usuario_id: extra[:usuario_id], producto_id: item[:producto_id],
            descripcion: producto&.first || item[:descripcion], categoria: producto&.last.presence || SIN_CATEGORIA,
            documento: doc[:numero], documento_tipo: tipo, documento_id: doc[:id],
            venta: signo * base, costo: signo * costo_de(item), descuento: signo * descuento_base(item, base),
            unidades_milesimas: signo * item[:cantidad_milesimas], autorizado_por_id: extra[:autorizado_por_id]
          )
        end
      end

      # La base sin ISV de cada tarifa del documento repartida entre sus líneas de esa tarifa, en proporción al total
      # de cada línea (método del mayor residuo): la suma de las partes es exacta.
      def repartir_bases(doc, items)
        items.group_by { |i| i[:tipo_isv] }.each_with_object({}) do |(tipo, del_tipo), partes|
          base = doc.fetch(BASE_POR_TIPO.fetch(tipo)).to_i
          total = del_tipo.sum { |i| i[:total_centavos] }
          if total.zero?
            del_tipo.each_with_index { |i, n| partes[i[:id]] = n.zero? ? base : 0 }
            next
          end
          exactas = del_tipo.map { |i| [ i[:id], Rational(base * i[:total_centavos], total) ] }
          sobra = base - exactas.sum { |_, r| r.floor }
          con_uno_mas = exactas.each_with_index.sort_by { |(_, r), n| [ -(r - r.floor), n ] }
                               .first(sobra).map { |(id, _), _| id }
          exactas.each { |id, r| partes[id] = r.floor + (con_uno_mas.include?(id) ? 1 : 0) }
        end
      end

      def costo_de(item)
        (item[:costo_unit_centavos] * item[:cantidad_milesimas] + Cantidad::ESCALA / 2) / Cantidad::ESCALA
      end

      def descuento_base(item, base)
        return 0 if item[:descuento_centavos].zero?
        return item[:descuento_centavos] if item[:total_centavos].zero?

        Rational(item[:descuento_centavos] * base, item[:total_centavos]).round(half: :up)
      end

      # { producto_id => [nombre, categoria] }
      def productos_de(ids)
        Producto.where(id: ids).pluck(:id, :nombre, :categoria).to_h { |id, nombre, cat| [ id, [ nombre, cat ] ] }
      end

      def nombres_usuarios
        @nombres_usuarios ||= Usuario.where(id: lineas.flat_map { |l| [ l.usuario_id, l.autorizado_por_id ] }.compact.uniq)
                                     .pluck(:id, :nombre).to_h
      end
  end
end
