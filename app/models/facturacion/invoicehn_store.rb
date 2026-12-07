# Store de invoicehn sobre las tablas de la app, uno por empresa (docs/PLAN.md, Fase 0 num. 3).
#
#   Facturacion::InvoicehnStore.new(empresa:, contexto: Facturacion::Contexto.new(sesion_caja:, usuario:))
#
# - issuer: `empresa.emisor(tienda:)` con la tienda de la caja del contexto.
# - authorizations_for / active_authorization: los `cai_rangos` de la caja del identificador.
# - save_document: inserta la Factura **completa** en un solo `create!` (es inmutable: totales, cliente,
#   `documento` = `Invoice#to_h`) y luego sus items. La forma ANULADA solo cambia estado, fecha, motivo y
#   `documento` (Art. 41). Un documento ya guardado que no viene anulado → Invoicehn::ImmutableDocument.
# - delete_document: `Factura#revertir_emision!` (solo para deshacer una emisión incompleta).
# - find / exists?: por número dentro de la empresa; `find` reconstruye con `Invoice.from_h(documento)`,
#   que conserva `prices_include_isv`, el ajuste por redondeo y el cierre por tarifa tal como se emitieron.
# - credit_notes_for: las notas de crédito de una factura, para el saldo y el redondeo de la gem (0.4).
#
# - precarga: (opcional, Facturacion::Precarga) authorizations_for y active_authorization leen los rangos ya cargados.
#   Solo para la salud del CAI de varias cajas; la emisión no la usa.
#
# Cada método fija el tenant de su empresa: el store nunca ve documentos de otra.
class Facturacion::InvoicehnStore
  TIPO_ISV = { gravado_15: "g15", gravado_18: "g18", exento: "exento", exonerado: "exonerado" }.freeze

  attr_reader :empresa, :contexto, :ultima_factura, :precarga

  def initialize(empresa:, contexto: nil, precarga: nil)
    @empresa = empresa
    @contexto = contexto
    @precarga = precarga
  end

  def issuer
    con_tenant { empresa.emisor(tienda: contexto&.tienda) }
  end

  def authorizations_for(identifier)
    con_tenant do
      caja, tipo = resolver(identifier)
      next [] if caja.nil?

      rangos_ordenados(caja, tipo).map { |rango| autorizacion(identifier, rango) }
    end
  end

  # Activa, no vencida en `on` (fecha de Honduras) y, con `next_sequence`, que cubra ese número.
  def active_authorization(identifier, next_sequence: nil, on: Date.current)
    con_tenant do
      caja, tipo = resolver(identifier)
      next if caja.nil?

      vigentes = rangos_ordenados(caja, tipo).select { |rango| rango.activo? && !rango.vencido?(en: on) }
      vigentes.select! { |rango| rango.cubre?(next_sequence) } if next_sequence
      rango = vigentes.min_by(&:rango_inicial)
      rango && autorizacion(identifier, rango)
    end
  end

  def save_document(document)
    con_tenant do
      existente = Factura.find_by(numero: document.correlative.to_s)
      if existente.nil?
        @ultima_factura = crear!(document)
      elsif document.annulled?
        anular!(existente, document)
      else
        raise Invoicehn::ImmutableDocument,
              "el documento #{document.correlative} ya está registrado y no puede modificarse (Art. 41)"
      end
      document
    end
  end

  def delete_document(document)
    con_tenant { Factura.find_by(numero: document.correlative.to_s)&.revertir_emision! }
    document
  end

  def find(correlative)
    con_tenant do
      factura = Factura.find_by(numero: correlative.to_s)
      raise Invoicehn::DocumentNotFound, "no existe el documento #{correlative}" if factura.nil?

      Invoicehn::Invoice.from_h(factura.documento)
    end
  end

  def exists?(correlative)
    con_tenant { Factura.exists?(numero: correlative.to_s) }
  end

  # Opcional en invoicehn 0.4: las notas de crédito (06) emitidas sobre la factura `correlative` (el estado de la tabla
  # manda: una nota anulada ya no cuenta). Con esto la gem controla el saldo de la factura y redondea cada nota para que todas sumen lo
  # cobrado (Invoicehn::CreditBalance).
  def credit_notes_for(correlative)
    con_tenant do
      factura = Factura.find_by(numero: correlative.to_s)
      next [] if factura.nil?

      Factura.nota_credito.emitida.where(factura_referencia_id: factura.id).order(:id)
             .map { |nota| Invoicehn::Invoice.from_h(nota.documento) }
    end
  end

  private
    def con_tenant(&) = ActsAsTenant.with_tenant(empresa, &)

    def rangos(caja, tipo) = CaiRango.where(caja: caja, tipo_documento: tipo)

    def rangos_ordenados(caja, tipo) = precarga ? precarga.rangos(caja, tipo) : rangos(caja, tipo).order(:rango_inicial).to_a

    def resolver(identifier) = precarga ? precarga.resolver(identifier) : Facturacion::Identificador.resolver(identifier)

    def autorizacion(identifier, rango)
      Invoicehn::Authorization.new(
        cai: rango.cai,
        range_start: Facturacion::Identificador.correlativo(identifier, rango.rango_inicial),
        range_end: Facturacion::Identificador.correlativo(identifier, rango.rango_final),
        limit_date: rango.fecha_limite
      )
    end

    def crear!(document)
      raise ArgumentError, "el store necesita un contexto (sesión de caja) para guardar documentos" if contexto.nil?

      caja, tipo = Facturacion::Identificador.resolver!(document.correlative.identifier)
      unless caja.id == contexto.sesion_caja.caja_id
        raise Invoicehn::ValidationError,
              "el documento #{document.correlative} no es de la caja de la sesión (#{contexto.caja.nombre})"
      end

      factura = Factura.create!(
        tienda: contexto.tienda, sesion_caja: contexto.sesion_caja, usuario: contexto.usuario,
        cai_rango: cai_rango!(caja, tipo, document), tipo_documento: tipo, numero: document.correlative.to_s,
        estado: document.annulled? ? :anulada : :emitida,
        anulada_at: (momento(document.annulled_at) if document.annulled?),
        motivo_anulacion: document.annulment_reason,
        cliente: cliente_de(document), **columnas_del_cliente(document.customer), **columnas_de_montos(document),
        factura_referencia: referencia_de(document), motivo: document.motivo.presence,
        documento: document.to_h
      )
      crear_items!(factura, document)
      factura
    end

    def anular!(factura, document)
      factura.update!(estado: :anulada, anulada_at: momento(document.annulled_at),
                      motivo_anulacion: document.annulment_reason, documento: document.to_h)
    end

    # El rango CAI de la caja con el CAI del documento que cubre su número.
    def cai_rango!(caja, tipo, document)
      numero = document.correlative.sequence
      rango = rangos(caja, tipo).where(cai: document.authorization.cai).detect { |r| r.cubre?(numero) }
      rango or raise Invoicehn::NoAuthorization,
                     "el CAI #{document.authorization.cai} no cubre el correlativo #{document.correlative}"
    end

    # El Cliente del catálogo solo si es el del documento (las pruebas de contrato traen otro adquirente).
    def cliente_de(document)
      cliente = contexto.cliente
      return if cliente.nil?

      rtn = document.customer.rtn&.to_s
      cliente if rtn.nil? || rtn == cliente.rtn
    end

    def referencia_de(document)
      return if document.reference.nil?

      referencia = contexto.referencia
      return referencia if referencia&.numero == document.reference.correlative.to_s

      Factura.find_by(numero: document.reference.correlative.to_s) # nil si es de fuera del sistema
    end

    def columnas_del_cliente(customer)
      columnas = { cliente_nombre: customer.name.presence || Invoicehn::Customer::CONSUMIDOR_FINAL_LEGEND,
                   cliente_rtn: customer.rtn&.to_s }
      if customer.consumidor_final?
        columnas[:cliente_identidad] = customer.identification_number.presence
      elsif customer.exonerado?
        columnas.merge!(orden_compra_exenta: customer.purchase_order.presence,
                        constancia_exonerado: customer.exoneration_registry.presence,
                        registro_sag: customer.sag_registry.presence)
      end
      columnas
    end

    # Igual que crear_documento! (test/support/documentos_helper.rb): bases e ISV por tarifa de invoicehn;
    # descuento sin ISV (como lo imprime el resumen); total = Invoice#total.
    def columnas_de_montos(document)
      resumen = document.summary
      base = ->(tratamiento) { centavos(resumen.bucket_for(tratamiento).base) }
      isv = ->(tratamiento) { centavos(resumen.bucket_for(tratamiento).isv) }
      {
        subtotal_exento_centavos: base.(:exento), subtotal_exonerado_centavos: base.(:exonerado),
        subtotal_g15_centavos: base.(:gravado_15), subtotal_g18_centavos: base.(:gravado_18),
        isv15_centavos: isv.(:gravado_15), isv18_centavos: isv.(:gravado_18),
        descuento_centavos: centavos(resumen.discount), total_centavos: centavos(document.total)
      }
    end

    def crear_items!(factura, document)
      document.line_items.each_with_index do |item, indice|
        linea = contexto.lineas[indice] || {}
        producto = linea[:producto]
        factura.items.create!(
          producto: producto, descripcion: item.description, cantidad_milesimas: milesimas(item.quantity),
          precio_unit_centavos: centavos(item.unit_price), descuento_centavos: centavos(item.discount),
          costo_unit_centavos: linea[:costo_unit_centavos] || producto&.costo_centavos.to_i,
          tipo_isv: TIPO_ISV.fetch(item.treatment.key) {
            raise Invoicehn::ValidationError, "tratamiento de ISV no soportado por la app: #{item.treatment}"
          },
          total_centavos: centavos(document.line_value(item).round_statutory)
        )
      end
    end

    # Money (BigDecimal) → centavos Integer, exacto.
    def centavos(money)
      valor = money.amount * 100
      raise Invoicehn::ValidationError, "monto con fracción de centavo: #{money}" unless valor.frac.zero?

      valor.to_i
    end

    # BigDecimal → milésimas Integer, exacto.
    def milesimas(cantidad)
      valor = cantidad * 1000
      raise Invoicehn::ValidationError, "la cantidad admite hasta 3 decimales: #{cantidad.to_s("F")}" unless valor.frac.zero?

      valor.to_i
    end

    def momento(fecha)
      fecha.nil? || fecha == Date.current ? Time.current : fecha.in_time_zone
    end
end
