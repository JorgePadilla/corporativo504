# Recibo sin CAI desde la caja (docs/DECISIONES.md, 22 de diciembre de 2026). Como Ventas::Cobrar, pero sin factura:
#
#   resultado = Ventas::EmitirRecibo.new(sesion_caja:, usuario:).emitir!(
#     lineas: [ { producto:, cantidad_milesimas: 2_000, descuento_centavos: 0 } ],
#     forma: :efectivo, efectivo_recibido_centavos: 50_000, referencia: nil, # efectivo, tarjeta o transferencia
#     cliente_documento: nil, cliente_nombre: nil,                         # opcionales: se proponen al facturarlo
#     token_cobro: "3f6c…", autorizador: nil, pin: nil
#   )
#   resultado.recibo / .stock_negativo / .repetida?
#
# Todo o nada, en una transacción (BEGIN IMMEDIATE en SQLite: los recibos de la base se guardan uno tras otro):
#   1. El correlativo siguiente de la caja (MAX + 1; el índice único caja + número es el respaldo).
#   2. El recibo con sus líneas tal como se cobran (precio del catálogo, descuento, tarifa y costo: el de la receta en
#      un servicio) y su pago (efectivo con recibido y vuelto, o la referencia del voucher).
#   3. Inventario::Kardex: `venta` por línea y el `consumo` de las recetas, con la referencia del recibo.
# Mismas validaciones de líneas, bodega y límite de descuento (con autorización por PIN) que Ventas::Cobrar.
# A crédito no: un recibo se cobra al emitirlo.
#
# Doble clic: la pantalla manda su `token_cobro`. Si ya hay un recibo con ese token en esta sesión y de este usuario,
# se devuelve ese (repetida? = true); si el token ya cobró una factura u otro recibo, se rechaza.
class Ventas::EmitirRecibo < Ventas::Cobrar
  Resultado = Data.define(:recibo, :stock_negativo, :repetida) do
    def repetida? = repetida
  end

  INTENTOS = 2

  def emitir!(lineas:, forma:, cliente_documento: nil, cliente_nombre: nil, efectivo_recibido_centavos: nil,
              referencia: nil, token_cobro: nil, autorizador: nil, pin: nil)
    token_cobro = Pago.normalizar_token_cobro(token_cobro)
    forma = forma.to_s
    ActsAsTenant.with_tenant(sesion_caja.empresa) do
      verificar_quien_emite!
      unless Recibo::FORMAS.include?(forma)
        raise Ventas::Error, "Un recibo se cobra al emitirlo: escoja efectivo, tarjeta o transferencia."
      end
      lineas = verificar_lineas!(lineas)
      verificar_bodega!
      autorizacion = autorizar_descuentos!(lineas, autorizador:, pin:)
      pago = pago_del_recibo(forma, efectivo_recibido_centavos, referencia)

      intento = 0
      begin
        intento += 1
        emitir_en_transaccion!(lineas, pago:, cliente_documento:, cliente_nombre:, token_cobro:, autorizacion:)
      rescue ActiveRecord::RecordNotUnique => error
        if token_cobro && (previo = Recibo.find_by(token_cobro: token_cobro))
          next repetido!(previo)
        end
        retry if intento < INTENTOS && error.message.include?("recibos")
        raise
      end
    end
  end

  private
    def emitir_en_transaccion!(lineas, pago:, cliente_documento:, cliente_nombre:, token_cobro:, autorizacion:)
      Recibo.transaction do
        if token_cobro
          previo = Recibo.find_by(token_cobro: token_cobro)
          next repetido!(previo) if previo
          if (cobrado = Pago.includes(:factura).find_by(token_cobro: token_cobro))
            raise Ventas::Error, "Esta pantalla ya cobró la venta #{cobrado.factura.numero}. Revise el carrito y cobre de nuevo."
          end
        end

        adquirente = adquirente_del_recibo(cliente_documento, cliente_nombre)
        items_ihn, montos = calcular_montos(lineas)
        numero = Recibo.where(caja_id: caja.id).maximum(:numero).to_i + 1
        recibo = Recibo.create!(
          tienda: caja.tienda, caja: caja, sesion_caja: sesion_caja, usuario: usuario, numero: numero,
          referencia: Recibo.referencia_para(caja, numero), estado: :pendiente, token_cobro: token_cobro,
          descuento_autorizado_por: autorizacion&.fetch(:autorizado_por), descuento_porcentaje: autorizacion&.fetch(:porcentaje),
          **adquirente, **montos, **pago.call(montos[:total_centavos])
        )
        lineas.zip(items_ihn).each do |linea, item_ihn|
          producto = linea[:producto]
          recibo.items.create!(
            producto: producto, descripcion: producto.nombre, unidad: producto.unidad, tipo_isv: producto.tipo_isv,
            cantidad_milesimas: linea[:cantidad_milesimas], precio_unit_centavos: linea[:precio_unit_centavos],
            descuento_centavos: linea[:descuento_centavos], costo_unit_centavos: costo_unitario(producto),
            total_centavos: centavos(item_ihn.included_value.round_statutory)
          )
        end
        negativas = lineas.flat_map { |linea| descontar_stock!(recibo.referencia, linea) }
        Resultado.new(recibo: recibo, stock_negativo: negativas.reverse.uniq(&:id).reverse, repetida: false)
      end
    end

    # El recibo con este token es este mismo envío (doble clic) si es de esta sesión y de este usuario.
    def repetido!(recibo)
      if recibo.sesion_caja_id == sesion_caja.id && recibo.usuario_id == usuario.id && !recibo.estado_anulado?
        return Resultado.new(recibo: recibo, stock_negativo: [], repetida: true)
      end

      raise Ventas::Error, "Esta pantalla ya cobró la venta con el recibo #{recibo.referencia}. Revise el carrito y cobre de nuevo."
    end

    # Usuario activo con permiso de vender en esta empresa, en su propia sesión abierta (o admin/supervisor de la tienda),
    # como Facturacion::Emision.
    def verificar_quien_emite!
      raise Ventas::Error, "#{caja.nombre} ya no tiene un turno abierto." unless sesion_caja.abierta?

      membresia = usuario && Membresia.activas.find_by(usuario_id: usuario.id, empresa_id: sesion_caja.empresa_id)
      unless usuario&.activo? && membresia && Permisos.permite?(membresia.rol, :vender) &&
             (membresia.tienda_id.nil? || membresia.tienda_id == caja.tienda_id)
        raise Ventas::Error, "#{usuario&.nombre || "Este usuario"} no tiene permiso para emitir recibos en esta tienda."
      end
      return if sesion_caja.usuario_id == usuario.id || Permisos.permite?(membresia.rol, :operar_cajas_tienda)

      raise Ventas::Error, "La sesión abierta de #{caja.nombre} es de otro usuario: abra su propia caja para cobrar."
    end

    # Las columnas del pago según el total (se calcula después): efectivo con recibido y vuelto, o la referencia.
    def pago_del_recibo(forma, recibido, referencia)
      if forma == "efectivo"
        if recibido.is_a?(Integer) && recibido > Pos::Monto::MAXIMO_CENTAVOS
          raise Ventas::Error, "El efectivo recibido pasa del máximo de #{Dinero.lempiras(Pos::Monto::MAXIMO_CENTAVOS)}."
        end
        lambda do |total|
          efectivo = recibido || total
          unless efectivo.is_a?(Integer) && efectivo >= total
            raise Ventas::Error,
                  "El efectivo recibido (#{Dinero.lempiras(efectivo.to_i)}) no alcanza para el total de #{Dinero.lempiras(total)}."
          end
          { forma: forma, efectivo_recibido_centavos: efectivo, vuelto_centavos: efectivo - total, referencia_pago: nil }
        end
      else
        ->(_total) { { forma: forma, efectivo_recibido_centavos: nil, vuelto_centavos: nil, referencia_pago: referencia.to_s.strip.presence } }
      end
    end

    # Los datos del cliente que se imprimen en el recibo y se proponen al facturarlo (RTN, identidad o nombre).
    def adquirente_del_recibo(documento, nombre)
      cliente, identidad = adquirente(documento, nombre)
      if cliente
        { cliente: cliente, cliente_nombre: cliente.nombre, cliente_rtn: cliente.rtn, cliente_identidad: nil }
      else
        { cliente: nil, cliente_nombre: identidad&.dig(:nombre) || Invoicehn::Customer::CONSUMIDOR_FINAL_LEGEND,
          cliente_rtn: nil, cliente_identidad: identidad&.dig(:numero) }
      end
    end

    # Desglose por tarifa con invoicehn (precios con ISV incluido), igual que la factura que saldrá del recibo.
    def calcular_montos(lineas)
      items_ihn = lineas.map do |linea|
        producto = linea[:producto]
        Invoicehn::LineItem.new(
          description: producto.nombre, quantity: Cantidad.a_rational(linea[:cantidad_milesimas]),
          unit_price: Invoicehn::Money.new(Rational(linea[:precio_unit_centavos], 100)),
          discount: Invoicehn::Money.new(Rational(linea[:descuento_centavos], 100)), treatment: producto.tratamiento_isv
        )
      end
      resumen = Invoicehn::TaxSummary.new(items_ihn, prices_include_isv: true)
      total = centavos(resumen.total)
      raise Ventas::Error, "El total de la venta es #{Dinero.lempiras(0)}: no hay nada que cobrar." unless total.positive?

      base = ->(tratamiento) { centavos(resumen.bucket_for(tratamiento).base) }
      isv = ->(tratamiento) { centavos(resumen.bucket_for(tratamiento).isv) }
      montos = {
        subtotal_exento_centavos: base.(:exento), subtotal_exonerado_centavos: base.(:exonerado),
        subtotal_g15_centavos: base.(:gravado_15), subtotal_g18_centavos: base.(:gravado_18),
        isv15_centavos: isv.(:gravado_15), isv18_centavos: isv.(:gravado_18),
        descuento_centavos: centavos(resumen.discount), total_centavos: total
      }
      [ items_ihn, montos ]
    end

    def centavos(money)
      valor = money.amount * 100
      raise Ventas::Error, "Monto con fracción de centavo: #{money}" unless valor.frac.zero?

      valor.to_i
    end
end
