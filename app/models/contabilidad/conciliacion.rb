# "Que todo cuadre": compara los libros con lo que el POS guardó, para un mes (y una tienda, o toda la empresa).
#
#   cuadre = Contabilidad::Conciliacion.new(periodo, tienda: nil)
#   cuadre.verificaciones   # => [Verificacion] (estado :ok, :aviso o :error)
#   cuadre.cuadra?          # ninguna en :error (lo pide el cierre de mes)
#
# Las comparaciones por hecho (ventas, ISV, inventario) usan la fecha del hecho de cada partida (fecha_origen si fue
# extemporánea), igual que los documentos: emitidas en el mes − anuladas en el mes (una anulación de otro mes resta en
# el mes en que se anuló, no cambia el mes de la factura). Los saldos (caja chica, recibos por facturar, valuación) son al
# último día del mes, con todas las partidas (también la apertura).
module Contabilidad
  class Conciliacion
    Verificacion = Data.define(:clave, :titulo, :estado, :esperado, :contabilizado, :detalle) do
      def diferencia = contabilizado.to_i - esperado.to_i
      def ok? = estado == :ok
      def error? = estado == :error
      def aviso? = estado == :aviso
      def para_guardar = { clave: clave.to_s, titulo: titulo, estado: estado.to_s, esperado: esperado, contabilizado: contabilizado, detalle: detalle }
    end

    VENTAS = { ventas_15: :subtotal_g15_centavos, ventas_18: :subtotal_g18_centavos, ventas_exentas: :subtotal_exento_centavos,
               ventas_exoneradas: :subtotal_exonerado_centavos }.freeze
    BASES = VENTAS.values.freeze
    ISV = { isv_15: :isv15_centavos, isv_18: :isv18_centavos }.freeze

    attr_reader :periodo, :tienda, :empresa

    def initialize(periodo, tienda: nil)
      @periodo = periodo
      @tienda = tienda
      @empresa = periodo.empresa
    end

    def verificaciones
      @verificaciones ||= ActsAsTenant.with_tenant(empresa) do
        [ partida_doble, completitud, ventas, isv, inventario, valuacion, caja, caja_chica, recibos, *verificaciones_de_bancos, *verificaciones_de_proveedores, *verificaciones_de_clientes ].compact
      end
    end

    def cuadra? = verificaciones.none?(&:error?)

    # Estimado del inventario de cada tienda al cierre del mes (lo usa el ajuste de valuación del cierre).
    def valor_estimado(tienda) = valor_actual(tienda) - ValorKardex.suma(kardex_de(tienda).where(created_at: hasta_at..))
    def saldo_inventario(tienda) = saldo(:inventario, Partida.contabilizadas.where(fecha: ..fin), tienda: tienda)

    def tiendas = @tiendas ||= (tienda ? [ tienda ] : ::Tienda.order(:establecimiento).to_a)

    private
      def ini = periodo.fecha_inicio
      def fin = periodo.fecha_fin
      def desde_at = @desde_at ||= Reportes::Periodo.dia(empresa.contabilidad_desde).begin
      def mes = @mes ||= Reportes::Periodo.mes(ini)
      def inicio_at = [ desde_at, mes.begin ].max
      def hasta_at = mes.end
      def en_el_mes = inicio_at...hasta_at

      def estado(ok, aviso: false) = ok ? :ok : (aviso ? :aviso : :error)

      def cuentas(clave) = CuentaEnlace.where(clave: clave.to_s).select(:cuenta_contable_id)

      def lineas(clave, partidas, tienda: self.tienda)
        relacion = PartidaLinea.joins(:partida).merge(partidas).where(cuenta_contable_id: cuentas(clave))
        tienda ? relacion.where(tienda_id: tienda.id) : relacion
      end

      # debe − haber de las líneas de la cuenta (o haber − debe con acreedora: true).
      def saldo(clave, partidas, tienda: self.tienda, acreedora: false)
        debe, haber = lineas(clave, partidas, tienda: tienda).pick(Arel.sql("COALESCE(SUM(partida_lineas.debe_centavos), 0)"),
                                                                  Arel.sql("COALESCE(SUM(partida_lineas.haber_centavos), 0)"))
        acreedora ? haber.to_i - debe.to_i : debe.to_i - haber.to_i
      end

      def partidas_por_hecho(origen_type)
        Partida.contabilizadas.where(origen_type: origen_type).where("COALESCE(partidas.fecha_origen, partidas.fecha) BETWEEN ? AND ?", ini, fin)
      end

      def facturas(tipo)
        relacion = ::Factura.where(tipo_documento: CaiRango::TIPOS_DOCUMENTO.fetch(tipo))
        tienda ? relacion.where(tienda_id: tienda.id) : relacion
      end

      def suma(relacion, columnas) = Array(columnas).sum { |c| relacion.sum(c) }

      # Lo emitido en el mes menos lo anulado en el mes (fecha de cada hecho, desde el inicio de la contabilidad).
      def neto(tipo, columnas)
        suma(facturas(tipo).where(created_at: en_el_mes), columnas) - suma(facturas(tipo).where(anulada_at: en_el_mes), columnas)
      end

      def partida_doble
        alcance = PartidaLinea.joins(:partida).merge(Partida.contabilizadas.where(fecha: ..fin))
        descuadradas = alcance.group(:partida_id).having("SUM(partida_lineas.debe_centavos) <> SUM(partida_lineas.haber_centavos)").count.keys
        debe, haber = alcance.pick(Arel.sql("COALESCE(SUM(debe_centavos), 0)"), Arel.sql("COALESCE(SUM(haber_centavos), 0)"))
        detalle = descuadradas.first(20).map { |id| "La partida ##{id} no cuadra" }
        Verificacion.new(clave: :partida_doble, titulo: "Partida doble: el debe y el haber cuadran", estado: estado(descuadradas.empty? && debe == haber),
                         esperado: debe.to_i, contabilizado: haber.to_i, detalle: detalle)
      end

      def completitud
        pendientes = Barrido.new(empresa).pendientes(hasta: fin)
        errores = ErrorContabilizacion.abiertos.order(:updated_at).to_a
        detalle = pendientes.map { |nombre, cantidad| "#{nombre}: #{cantidad} sin contabilizar" } +
                  errores.first(20).map { |e| "Error en #{e.origen_type} ##{e.origen_id} (#{e.evento}): #{e.mensaje}" }
        total = pendientes.values.sum + errores.size
        Verificacion.new(clave: :completitud, titulo: "Todo lo del POS tiene su partida", estado: estado(total.zero?),
                         esperado: 0, contabilizado: total, detalle: detalle)
      end

      def ventas
        detalle = []
        ok = true
        esperado = contabilizado = 0
        VENTAS.map { |clave, columna| [ clave, neto(:factura, columna) ] }
              .push([ :devoluciones, -neto(:nota_credito, BASES) ]).each do |clave, e|
          c = clave == :devoluciones ? -saldo(clave, partidas_por_hecho("Factura")) : saldo(clave, partidas_por_hecho("Factura"), acreedora: true)
          ok &&= e == c
          detalle << "#{CatalogoBase.uso_del_enlace(clave)}: POS #{Dinero.lempiras(e)}, libros #{Dinero.lempiras(c)}" if e.nonzero? || c.nonzero?
          esperado += e
          contabilizado += c
        end
        otras = facturas(:factura).where(anulada_at: en_el_mes).where(created_at: ...mes.begin).pluck(:numero)
        detalle << "Anuladas este mes, emitidas en meses anteriores: #{otras.first(20).join(", ")}" if otras.any?
        Verificacion.new(clave: :ventas, titulo: "Ventas netas = facturas emitidas − anuladas − notas de crédito del mes",
                         estado: estado(ok), esperado: esperado, contabilizado: contabilizado, detalle: detalle)
      end

      def isv
        detalle = []
        ok = true
        esperado = contabilizado = 0
        ISV.each do |clave, columna|
          e = neto(:factura, columna) - neto(:nota_credito, columna)
          c = saldo(clave, partidas_por_hecho("Factura"), acreedora: true)
          ok &&= e == c
          detalle << "#{CatalogoBase.uso_del_enlace(clave)}: POS #{Dinero.lempiras(e)}, libros #{Dinero.lempiras(c)}"
          esperado += e
          contabilizado += c
        end
        Verificacion.new(clave: :isv, titulo: "ISV por pagar = débito fiscal de facturas y notas del mes", estado: estado(ok),
                         esperado: esperado, contabilizado: contabilizado, detalle: detalle)
      end

      # Exacto: el inventario de las partidas automáticas = el valor del kardex desde el inicio (por tienda).
      def inventario
        filas = tiendas.map do |t|
          kardex = ValorKardex.suma(kardex_de(t).where(created_at: desde_at...hasta_at))
          libros = saldo(:inventario, Partida.contabilizadas.tipo_automatica.where("COALESCE(partidas.fecha_origen, partidas.fecha) <= ?", fin), tienda: t)
          [ t, kardex, libros ]
        end
        detalle = filas.reject { |_, k, l| k == l }.map { |t, k, l| "#{t.nombre}: kardex #{Dinero.lempiras(k)}, libros #{Dinero.lempiras(l)}" }
        Verificacion.new(clave: :inventario, titulo: "Inventario = valor del kardex (movimientos desde el inicio)",
                         estado: estado(detalle.empty?), esperado: filas.sum { _2 }, contabilizado: filas.sum { _3 }, detalle: detalle)
      end

      # Aviso: el saldo de Inventario contra el valor a costo promedio (las anulaciones y los conteos entran al costo de
      # su día y una compra con existencia negativa reinicia el promedio). El cierre de mes lo ajusta.
      def valuacion
        filas = tiendas.map { |t| [ t, valor_estimado(t), saldo_inventario(t) ] }
        detalle = filas.reject { |_, v, s| v == s }.map { |t, v, s| "#{t.nombre}: a costo promedio #{Dinero.lempiras(v)}, en libros #{Dinero.lempiras(s)} (diferencia #{Dinero.lempiras(v - s)})" }
        Verificacion.new(clave: :valuacion, titulo: "Valuación: saldo de Inventario contra costo promedio (se ajusta al cerrar)",
                         estado: estado(detalle.empty?, aviso: true), esperado: filas.sum { _2 }, contabilizado: filas.sum { _3 }, detalle: detalle)
      end

      # Por turno cerrado en el mes: la caja del turno en libros = efectivo contado − fondo inicial.
      def caja
        sesiones = ::SesionCaja.cerradas.where(cerrada_at: en_el_mes).where(abierta_at: desde_at..).includes(:caja).order(:cerrada_at)
        sesiones = sesiones.joins(:caja).where(cajas: { tienda_id: tienda.id }) if tienda
        filas = sesiones.map do |s|
          libros = PartidaLinea.joins(:partida).merge(Partida.contabilizadas.where(sesion_caja_id: s.id))
                               .where(cuenta_contable_id: cuentas(:caja)).pick(Arel.sql("COALESCE(SUM(debe_centavos - haber_centavos), 0)")).to_i
          [ s, s.efectivo_contado_centavos.to_i - s.fondo_inicial_centavos, libros ]
        end
        detalle = filas.reject { |_, e, l| e == l }.first(20).map do |s, e, l|
          "#{s.caja.nombre}, turno cerrado el #{I18n.l(s.cerrada_at.in_time_zone(Reportes::Periodo::ZONA), format: "%-d/%m %H:%M")}: contado − fondo #{Dinero.lempiras(e)}, libros #{Dinero.lempiras(l)}"
        end
        Verificacion.new(clave: :caja, titulo: "Caja de cada turno = efectivo contado − fondo inicial", estado: estado(detalle.empty?),
                         esperado: filas.sum { _2 }, contabilizado: filas.sum { _3 }, detalle: detalle)
      end

      # Saldo de caja chica en libros (con la apertura) = saldo de la caja chica al último día del mes.
      def caja_chica
        cajas = ::CajaChica.where(created_at: ...hasta_at).includes(:tienda)
        cajas = cajas.where(tienda_id: tienda.id) if tienda
        return nil if cajas.none?

        filas = cajas.map do |c|
          despues = ::MovimientoCajaChica.where(caja_chica_id: c.id, created_at: hasta_at..)
          movido = despues.where(tipo: "reposicion").sum(:monto_centavos) - despues.where(tipo: "gasto").sum(:monto_centavos) +
                   despues.where(tipo: "ajuste").sum(:monto_centavos)
          [ c, c.saldo_centavos - movido, saldo(:caja_chica, Partida.contabilizadas.where(fecha: ..fin), tienda: c.tienda) ]
        end
        detalle = filas.reject { |_, e, l| e == l }.map { |c, e, l| "#{c.tienda.nombre}: caja chica #{Dinero.lempiras(e)}, libros #{Dinero.lempiras(l)}" }
        Verificacion.new(clave: :caja_chica, titulo: "Caja chica en libros = saldo de la caja chica", estado: estado(detalle.empty?),
                         esperado: filas.sum { _2 }, contabilizado: filas.sum { _3 }, detalle: detalle)
      end

      # Ventas e ISV por facturar en libros = la base y el ISV de los recibos pendientes al último día del mes.
      def recibos
        pendientes = recibos_pendientes_al(hasta_at)
        base = pendientes.sum { |r| BASES.sum { |c| r.public_send(c) } }
        impuesto = pendientes.sum(&:isv_centavos)
        partidas = Partida.contabilizadas.where(fecha: ..fin)
        libros_base = saldo(:ventas_por_facturar, partidas, acreedora: true)
        libros_isv = saldo(:isv_por_facturar, partidas, acreedora: true)
        detalle = [ "#{pendientes.size} recibos pendientes: base #{Dinero.lempiras(base)} (libros #{Dinero.lempiras(libros_base)}), " \
                    "ISV #{Dinero.lempiras(impuesto)} (libros #{Dinero.lempiras(libros_isv)})" ]
        Verificacion.new(clave: :recibos, titulo: "Recibos por facturar = recibos pendientes", estado: estado(base == libros_base && impuesto == libros_isv),
                         esperado: base + impuesto, contabilizado: libros_base + libros_isv, detalle: detalle)
      end

      def recibos_pendientes_al(instante)
        relacion = ::Recibo.where(created_at: ...instante).where("recibos.anulado_at IS NULL OR recibos.anulado_at >= ?", instante)
        relacion = relacion.where(tienda_id: tienda.id) if tienda
        facturados = ::Pago.joins(:factura).where.not(recibo_id: nil).where(facturas: { created_at: ...instante })
                           .where("facturas.anulada_at IS NULL OR facturas.anulada_at >= ?", instante).select(:recibo_id)
        relacion.where.not(id: facturados).to_a
      end

      # Fase 4 (bancos): avisos de toda la empresa (no bloquean el cierre del mes; con filtro de tienda no aplican).
      def verificaciones_de_bancos = tienda ? [] : [ tarjetas, bancos ]

      # Tarjetas por liquidar en libros = saldo de apertura + cobros con tarjeta del POS (facturas, recibos, notas de
      # crédito y sus anulaciones) − lo que el banco ya liquidó (neto + comisión). Aviso: una partida manual lo mueve.
      def tarjetas
        hasta = hasta_at
        facturas = ::Pago.joins(:factura).where(forma: "tarjeta", recibo_id: nil)
        cobradas = facturas.merge(::Factura.factura).where(facturas: { created_at: desde_at...hasta }).sum(:monto_centavos) -
                   facturas.merge(::Factura.factura).where(facturas: { anulada_at: desde_at...hasta }).sum(:monto_centavos)
        devueltas = facturas.merge(::Factura.nota_credito).where(facturas: { created_at: desde_at...hasta }).sum(:monto_centavos) -
                    facturas.merge(::Factura.nota_credito).where(facturas: { anulada_at: desde_at...hasta }).sum(:monto_centavos)
        recibos = ::Recibo.where(forma: "tarjeta")
        con_recibo = recibos.where(created_at: desde_at...hasta).sum(:total_centavos) - recibos.where(anulado_at: desde_at...hasta).sum(:total_centavos)
        liquidaciones = ::MovimientoBancario.tipo_liquidacion_tarjetas.where(fecha: ..fin)
        liquidado = liquidaciones.sum("monto_centavos + comision_centavos") -
                    liquidaciones.where(anulado_at: ...hasta).sum("monto_centavos + comision_centavos")
        apertura = saldo(:tarjetas_por_liquidar, Partida.contabilizadas.tipo_apertura, tienda: nil)
        esperado = apertura + cobradas - devueltas + con_recibo - liquidado
        libros = saldo(:tarjetas_por_liquidar, Partida.contabilizadas.where(fecha: ..fin), tienda: nil)
        return nil if [ apertura, cobradas, devueltas, con_recibo, liquidado, libros ].all?(&:zero?)

        detalle = [ "Cobros con tarjeta #{Dinero.lempiras(cobradas + con_recibo - devueltas)}, liquidado por el banco #{Dinero.lempiras(liquidado)}" ]
        Verificacion.new(clave: :tarjetas, titulo: "Tarjetas por liquidar = cobros con tarjeta − liquidaciones del banco",
                         estado: estado(esperado == libros, aviso: true), esperado: esperado, contabilizado: libros, detalle: detalle)
      end

      # Cada cuenta bancaria con saldo o movimientos: conciliada (cerrada) al último día del mes.
      def bancos
        cuentas = ::CuentaBancaria.en_orden.to_a.select { |c| c.saldo_libros(hasta: fin).nonzero? || c.movimientos.where(fecha: ini..fin).exists? }
        return nil if cuentas.empty?

        sin_conciliar = cuentas.reject { |c| c.conciliaciones.cerradas.exists?(fecha_corte: fin) }
        detalle = sin_conciliar.map { |c| "#{c.etiqueta}: sin conciliación cerrada al #{I18n.l(fin)} (libros #{Dinero.lempiras(c.saldo_libros(hasta: fin))})" }
        Verificacion.new(clave: :bancos, titulo: "Cuentas bancarias conciliadas al cierre del mes", estado: estado(sin_conciliar.empty?, aviso: true),
                         esperado: cuentas.size, contabilizado: cuentas.size - sin_conciliar.size, detalle: detalle)
      end

      # Fase 5 (proveedores): de toda la empresa. Errores: el auxiliar tiene que dar lo mismo que la cuenta de control.
      def verificaciones_de_proveedores = tienda ? [] : [ proveedores, compras_por_facturar ]

      # Documentos (y pagos) con su partida hasta el fin del mes y sin anulación hasta entonces.
      def vigentes_al_fin(modelo)
        partidas = Partida.contabilizadas.where(origen_type: modelo.name, fecha: ..fin)
        modelo.where(id: partidas.where(evento: "registro").select(:origen_id)).where.not(id: partidas.where(evento: "anulacion").select(:origen_id))
      end

      # Proveedores (cuentas por pagar) = documentos de proveedores vigentes − sus pagos.
      def proveedores
        documentos = vigentes_al_fin(::DocumentoProveedor)
        esperado = documentos.sum(:total_centavos) - vigentes_al_fin(::PagoProveedor).sum(:monto_centavos)
        libros = saldo(:proveedores, Partida.contabilizadas.where(fecha: ..fin), tienda: nil, acreedora: true)
        return nil if esperado.zero? && libros.zero? && !::DocumentoProveedor.exists?

        detalle = [ "#{documentos.count} documentos registrados; por pagar según los documentos #{Dinero.lempiras(esperado)}, en libros #{Dinero.lempiras(libros)}" ]
        Verificacion.new(clave: :proveedores, titulo: "Proveedores = saldo de los documentos por pagar", estado: estado(esperado == libros),
                         esperado: esperado, contabilizado: libros, detalle: detalle)
      end

      # Compras recibidas por facturar = lo que el bodeguero recibió (kardex) − lo que ya cubren facturas de proveedor.
      def compras_por_facturar
        cuentas = cuentas(:compras_por_facturar)
        recibidas = Partida.contabilizadas.where(origen_type: "Compra", fecha: ..fin)
        recibido = PartidaLinea.where(partida_id: recibidas.select(:id), cuenta_contable_id: cuentas).sum("haber_centavos - debe_centavos")
        enlaces = ::DocumentoProveedorCompra.where(documento_proveedor_id: vigentes_al_fin(::DocumentoProveedor).select(:id))
        esperado = recibido - enlaces.sum(:valor_centavos)
        libros = saldo(:compras_por_facturar, Partida.contabilizadas.where(fecha: ..fin), tienda: nil, acreedora: true)
        return nil if esperado.zero? && libros.zero? && !recibidas.exists?

        sin_factura = ::Compra.where(id: recibidas.select(:origen_id)).where.not(id: enlaces.select(:compra_id)).count
        Verificacion.new(clave: :compras_por_facturar, titulo: "Compras por facturar = compras recibidas sin factura del proveedor",
                         estado: estado(esperado == libros), esperado: esperado, contabilizado: libros,
                         detalle: [ "#{sin_factura} compras sin factura del proveedor" ])
      end

      # Fase 6 (cuentas por cobrar): de toda la empresa. Error: el auxiliar tiene que dar lo mismo que Clientes.
      def verificaciones_de_clientes = tienda ? [] : [ clientes ]

      # Clientes = cuentas por cobrar (ventas al crédito con su partida, saldos iniciales) − abonos − notas de crédito al
      # crédito − facturas al crédito anuladas, todo con su partida hasta el fin del mes.
      def clientes
        partidas = Partida.contabilizadas.where(fecha: ..fin)
        emitidas = partidas.where(origen_type: "Factura", evento: "emision").select(:origen_id)
        anuladas = partidas.where(origen_type: "Factura", evento: "anulacion").select(:origen_id)
        ventas = ::CuentaPorCobrar.origen_venta.where(factura_id: emitidas)
        con_credito = ::Pago.joins(:factura).merge(::Factura.nota_credito).where(forma: "credito")
        notas = con_credito.where(factura_id: emitidas).sum(:monto_centavos) - con_credito.where(factura_id: anuladas).sum(:monto_centavos)
        esperado = ventas.sum(:monto_centavos) - ventas.where(factura_id: anuladas).sum(:monto_centavos) +
                   vigentes_al_fin(::CuentaPorCobrar).sum(:monto_centavos) - vigentes_al_fin(::AbonoCliente).sum(:monto_centavos) - notas
        libros = saldo(:clientes, partidas, tienda: nil)
        return nil if esperado.zero? && libros.zero? && !::CuentaPorCobrar.exists?

        detalle = [ "#{ventas.count} ventas al crédito; por cobrar según el auxiliar #{Dinero.lempiras(esperado)}, en libros #{Dinero.lempiras(libros)}" ]
        Verificacion.new(clave: :clientes, titulo: "Clientes = saldo de las cuentas por cobrar", estado: estado(esperado == libros),
                         esperado: esperado, contabilizado: libros, detalle: detalle)
      end

      def kardex_de(tienda) = ::MovimientoInventario.where(bodega_id: ::Bodega.where(tienda_id: tienda.id).select(:id))
      def valor_actual(tienda) = ::Producto.valor_en(::Bodega.where(tienda_id: tienda.id))
  end
end
