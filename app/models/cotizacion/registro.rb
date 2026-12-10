# Frente dueño: pos (docs/CONTRATOS.md). Emisión, consulta, precarga en caja y cambio de estado de una cotización.
#
#   cotizacion = Cotizacion.registrar!(
#     tienda: caja.tienda, caja: caja, usuario: Current.usuario,
#     lineas: [ { producto:, cantidad_milesimas: 2_000, descuento_centavos: 0 } ],
#     cliente_documento: "08019005123499", cliente_nombre: "Distribuidora, S.A.",
#     dias_vigencia: 15, notas: "Entrega en bodega"
#   )
#   cotizacion.referencia # => "COT-000001"
#
# - No consume CAI ni avanza `series_documento`, no registra pagos ni movimientos en `Inventario::Kardex`.
# - El desglose por tarifa e ISV lo calcula `Invoicehn::TaxSummary` en modo `prices_include_isv: true` para que
#   cuadre al centavo con la factura cuando se cobre.
# - El correlativo `numero` avanza por empresa dentro de una transacción con reintento ante `RecordNotUnique`.
module Cotizacion::Registro
  extend ActiveSupport::Concern

  FORMATO_REFERENCIA = "COT-%06d".freeze
  VIGENCIA_DIAS = 15
  VIGENCIA_MINIMA_DIAS = 1
  VIGENCIA_MAXIMA_DIAS = 90
  INTENTOS = 2

  Precarga = Data.define(:lineas, :datos, :avisos)
  LineaPrecargada = Data.define(:producto, :cantidad_texto, :descuento_texto)

  included do
    scope :recientes, -> { order(numero: :desc, id: :desc) }
    scope :vigentes, ->(en: fecha_hoy) { estado_abierta.where("vence_el >= ?", en) }
    scope :vencidas, ->(en: fecha_hoy) { estado_abierta.where("vence_el < ?", en) }
    scope :buscar, ->(texto) {
      q = texto.to_s.strip
      next all if q.empty?

      patron = "%#{sanitize_sql_like(q.downcase)}%"
      if (coincidencia = /\A(?:cot-?)?0*(\d+)\z/i.match(q))
        where("numero = :num OR LOWER(cliente_nombre) LIKE :q OR COALESCE(cliente_rtn, '') LIKE :q",
              num: coincidencia[1].to_i, q: patron)
      else
        where("LOWER(cliente_nombre) LIKE :q OR COALESCE(cliente_rtn, '') LIKE :q", q: patron)
      end
    }
  end

  class_methods do
    def fecha_hoy = Time.current.in_time_zone(Reportes::Periodo::ZONA).to_date

    def registrar!(tienda:, usuario:, lineas:, caja: nil, cliente_documento: nil, cliente_nombre: nil,
                   dias_vigencia: VIGENCIA_DIAS, notas: nil)
      raise ArgumentError, "tienda es obligatoria" unless tienda.is_a?(Tienda)

      ActsAsTenant.with_tenant(tienda.empresa) do
        verificar_tienda_y_caja!(tienda, caja)
        verificar_usuario!(tienda, usuario)
        dias = verificar_vigencia!(dias_vigencia)
        lineas_limpias = verificar_lineas!(lineas)
        adquirente = resolver_adquirente!(cliente_documento, cliente_nombre)
        items_ihn, montos = calcular_montos!(lineas_limpias)

        guardar_con_correlativo!(
          tienda: tienda, caja: caja, usuario: usuario, vence_el: fecha_hoy + dias,
          notas: notas.to_s.strip.presence, adquirente: adquirente, montos: montos,
          lineas: lineas_limpias, items_ihn: items_ihn
        )
      end
    end

    private
      def verificar_tienda_y_caja!(tienda, caja)
        raise Ventas::Error, "La tienda #{tienda.nombre} está inactiva." unless tienda.activa?
        return if caja.nil?
        return if caja.empresa_id == tienda.empresa_id && caja.tienda_id == tienda.id

        raise Ventas::Error, "La caja no pertenece a #{tienda.nombre}."
      end

      def verificar_usuario!(tienda, usuario)
        empresa = tienda.empresa
        membresia = usuario && Membresia.activas.find_by(usuario_id: usuario.id, empresa_id: empresa.id)
        en_tienda = membresia && (membresia.tienda_id.nil? || membresia.tienda_id == tienda.id)
        return if usuario&.activo? && en_tienda && Permisos.permite?(membresia.rol, :vender)

        raise Ventas::Error,
              "#{usuario&.nombre || "Este usuario"} no tiene permiso para emitir cotizaciones en #{tienda.nombre}."
      end

      def verificar_vigencia!(dias_vigencia)
        dias =
          if dias_vigencia.is_a?(Integer)
            dias_vigencia
          elsif dias_vigencia.present?
            Integer(dias_vigencia.to_s.strip, 10)
          else
            VIGENCIA_DIAS
          end
        if dias < VIGENCIA_MINIMA_DIAS || dias > VIGENCIA_MAXIMA_DIAS
          raise Ventas::Error,
                "La vigencia debe estar entre #{VIGENCIA_MINIMA_DIAS} y #{VIGENCIA_MAXIMA_DIAS} días."
        end
        dias
      rescue ArgumentError, TypeError
        raise Ventas::Error, "La vigencia en días debe ser un número entero."
      end

      def verificar_lineas!(lineas)
        lineas = Array(lineas)
        raise Ventas::Error, "Agregue al menos un producto a la cotización." if lineas.empty?

        lineas.map do |linea|
          producto = linea.fetch(:producto)
          cantidad = linea.fetch(:cantidad_milesimas)
          descuento = linea.fetch(:descuento_centavos, 0) || 0
          unless cantidad.is_a?(Integer) && descuento.is_a?(Integer)
            raise ArgumentError, "cantidad_milesimas y descuento_centavos son Integer"
          end

          unless producto.activo?
            raise Ventas::Error, "#{producto.nombre} está desactivado y no se puede cotizar."
          end
          raise Ventas::Error, "La cantidad de #{producto.nombre} debe ser mayor que cero." unless cantidad.positive?
          if cantidad > Ventas::Cobrar::CANTIDAD_MAXIMA
            raise Ventas::Error,
                  "La cantidad de #{producto.nombre} pasa del máximo de #{Cantidad.formatear(Ventas::Cobrar::CANTIDAD_MAXIMA)}."
          end
          if Ventas::Cobrar::UNIDADES_ENTERAS.include?(producto.unidad) && (cantidad % Cantidad::ESCALA).nonzero?
            raise Ventas::Error, "#{producto.nombre} se vende por unidad: la cantidad debe ser entera."
          end

          valor = Ventas::Cobrar.valor_linea(producto.precio_centavos, cantidad)
          if descuento.negative? || descuento > valor
            raise Ventas::Error,
                  "El descuento de #{producto.nombre} debe estar entre #{Dinero.lempiras(0)} y #{Dinero.lempiras(valor)}."
          end

          { producto: producto, cantidad_milesimas: cantidad, precio_unit_centavos: producto.precio_centavos,
            descuento_centavos: descuento }
        end
      end

      def resolver_adquirente!(documento, nombre)
        nombre_limpio = nombre.to_s.strip.presence
        tipo, numero = Cliente.documento_de_venta(documento)

        case tipo
        when :rtn
          cliente = Cliente.con_rtn!(numero, nombre: nombre_limpio)
          { cliente: cliente, cliente_nombre: cliente.nombre, cliente_rtn: cliente.rtn, cliente_identidad: nil }
        when :identidad
          { cliente: nil, cliente_nombre: nombre_limpio || Invoicehn::Customer::CONSUMIDOR_FINAL_LEGEND,
            cliente_rtn: nil, cliente_identidad: numero }
        else
          { cliente: nil, cliente_nombre: nombre_limpio || Invoicehn::Customer::CONSUMIDOR_FINAL_LEGEND,
            cliente_rtn: nil, cliente_identidad: nil }
        end
      end

      def calcular_montos!(lineas)
        items_ihn = lineas.map do |linea|
          producto = linea[:producto]
          Invoicehn::LineItem.new(
            description: producto.nombre,
            quantity: Cantidad.a_rational(linea[:cantidad_milesimas]),
            unit_price: Invoicehn::Money.new(Rational(linea[:precio_unit_centavos], 100)),
            discount: Invoicehn::Money.new(Rational(linea[:descuento_centavos], 100)),
            treatment: producto.tratamiento_isv
          )
        end
        resumen = Invoicehn::TaxSummary.new(items_ihn, prices_include_isv: true)
        total = centavos_de_money(resumen.total)
        unless total.positive?
          raise Ventas::Error, "El total de la cotización es #{Dinero.lempiras(0)}: no hay nada que cotizar."
        end

        base = ->(tratamiento) { centavos_de_money(resumen.bucket_for(tratamiento).base) }
        isv = ->(tratamiento) { centavos_de_money(resumen.bucket_for(tratamiento).isv) }
        montos = {
          subtotal_exento_centavos: base.(:exento),
          subtotal_exonerado_centavos: base.(:exonerado),
          subtotal_g15_centavos: base.(:gravado_15),
          subtotal_g18_centavos: base.(:gravado_18),
          isv15_centavos: isv.(:gravado_15),
          isv18_centavos: isv.(:gravado_18),
          descuento_centavos: centavos_de_money(resumen.discount),
          total_centavos: total
        }
        [ items_ihn, montos ]
      end

      def guardar_con_correlativo!(tienda:, caja:, usuario:, vence_el:, notas:, adquirente:, montos:, lineas:, items_ihn:)
        intento = 0
        begin
          intento += 1
          transaction(requires_new: true) do
            cotizacion = create!(
              tienda: tienda, caja: caja, usuario: usuario, numero: siguiente_numero(tienda.empresa_id),
              estado: :abierta, vence_el: vence_el, notas: notas, **adquirente, **montos
            )
            lineas.zip(items_ihn).each do |linea, item_ihn|
              producto = linea[:producto]
              cotizacion.items.create!(
                producto: producto, descripcion: producto.nombre, unidad: producto.unidad,
                tipo_isv: producto.tipo_isv, cantidad_milesimas: linea[:cantidad_milesimas],
                precio_unit_centavos: linea[:precio_unit_centavos], descuento_centavos: linea[:descuento_centavos],
                total_centavos: centavos_de_money(item_ihn.included_value.round_statutory)
              )
            end
            cotizacion
          end
        rescue ActiveRecord::RecordNotUnique => error
          retry if intento < INTENTOS && error.message.include?("cotizaciones")
          raise
        rescue ActiveRecord::RecordInvalid => error
          retry if intento < INTENTOS && error.record.is_a?(Cotizacion) && error.record.errors.of_kind?(:numero, :taken)
          raise Ventas::Error, error.record.errors.full_messages.to_sentence
        end
      end

      def siguiente_numero(empresa_id) = where(empresa_id: empresa_id).maximum(:numero).to_i + 1

      def centavos_de_money(money)
        valor = money.amount * 100
        raise Ventas::Error, "Monto con fracción de centavo: #{money}" unless valor.frac.zero?

        valor.to_i
      end
  end

  def referencia = format(FORMATO_REFERENCIA, numero)

  def vigente?(en: self.class.fecha_hoy) = estado_abierta? && vence_el >= en

  def vencida?(en: self.class.fecha_hoy) = estado_abierta? && vence_el < en

  def estado_visible(en: self.class.fecha_hoy) = vencida?(en: en) ? "vencida" : estado

  def con_rtn? = cliente_rtn.present?

  def facturar!(factura)
    unless factura.is_a?(Factura) && factura.empresa_id == empresa_id && factura.factura?
      raise ArgumentError, "factura debe ser una Factura (01) de la misma empresa"
    end
    if estado_facturada?
      raise Ventas::Error, "La cotización #{referencia} ya fue facturada (#{self.factura&.numero})."
    end
    if estado_cancelada?
      raise Ventas::Error, "La cotización #{referencia} está cancelada y no se puede facturar."
    end

    update!(estado: :facturada, factura: factura, facturada_at: Time.current)
  end

  def cancelar!
    unless estado_abierta?
      raise Ventas::Error, "La cotización #{referencia} ya está #{estado} y no se puede cancelar."
    end

    update!(estado: :cancelada, cancelada_at: Time.current)
  end

  # Líneas y datos del cliente listos para precargar el carrito de caja (`Pos::BaseController#preparar_pantalla`).
  # Si la cotización sigue vigente y el precio del catálogo subió, ajusta `descuento_centavos` para mantener el neto
  # cotizado sin romper la regla de `Ventas::Cobrar` (precio unitario siempre del catálogo).
  def precarga_para_caja(en: self.class.fecha_hoy)
    avisos = []
    es_vigente = vigente?(en: en)
    if vencida?(en: en)
      avisos << "La cotización #{referencia} venció el #{vence_el.strftime("%d/%m/%Y")}: se cargaron los precios actuales del catálogo."
    end

    lineas = items.includes(:producto).order(:id).filter_map do |item|
      producto = item.producto
      unless producto&.activo?
        avisos << "#{item.descripcion} está desactivado y se omitió del carrito."
        next
      end

      bruto_actual = Ventas::Cobrar.valor_linea(producto.precio_centavos, item.cantidad_milesimas)
      descuento =
        if es_vigente && producto.precio_centavos > item.precio_unit_centavos
          avisos << "Se ajustó el descuento de #{producto.nombre} para respetar el precio cotizado en #{referencia}."
          [ bruto_actual - item.total_centavos, 0 ].max
        else
          [ item.descuento_centavos, bruto_actual ].min
        end

      LineaPrecargada.new(
        producto: producto,
        cantidad_texto: Cantidad.formatear(item.cantidad_milesimas).delete(","),
        descuento_texto: descuento.positive? ? format("%.2f", Rational(descuento, 100)) : ""
      )
    end

    documento = cliente_rtn.presence || cliente_identidad.presence
    nombre = cliente_nombre == Invoicehn::Customer::CONSUMIDOR_FINAL_LEGEND ? "" : cliente_nombre
    datos = {
      tipo_cliente: cliente_rtn.present? ? "rtn" : "consumidor_final",
      cliente_documento: documento.to_s,
      cliente_nombre: nombre.to_s,
      cotizacion_id: id
    }
    Precarga.new(lineas: lineas, datos: datos, avisos: avisos.uniq)
  end
end
