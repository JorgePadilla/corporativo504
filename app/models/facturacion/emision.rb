# Emite una Factura (01) o una Nota de Crédito (06) con invoicehn y la guarda completa (docs/CONTRATOS.md,
# "Costuras entre frentes"). Firma congelada:
#
#   Facturacion::Emision.new(sesion_caja:, usuario:).emitir!(
#     tipo: :factura,              # :factura | :nota_credito
#     lineas: [ { producto:, cantidad_milesimas:, precio_unit_centavos:, descuento_centavos: 0 } ],
#     cliente: nil,                # Cliente o nil (CONSUMIDOR FINAL)
#     cliente_identidad: nil,      # obligatorio si el total pasa de L 10,000 sin RTN
#     referencia: nil,             # la Factura original en una nota de crédito
#     motivo: nil                  # obligatorio en una nota de crédito
#   ) # => Factura ya guardada con items y `documento`
#
# - Precios con ISV incluido (`prices_include_isv: true`): el total es la suma de los precios de góndola.
#   `precio_unit_centavos` por omisión es el del producto; `descuento_centavos` por omisión 0.
# - Claves opcionales de cada línea (las usa la nota de crédito para acreditar lo que se facturó, no lo que hoy dice
#   el catálogo): `descripcion:` (por omisión el nombre del producto), `tipo_isv:` ("g15", "g18", "exento",
#   "exonerado"; por omisión la tarifa del producto) y `costo_unit_centavos:` (por omisión el costo del producto).
# - `cliente_identidad`: el número de identidad (String) o un Hash `{ nombre:, numero:, tipo: "DNI" }`.
#   El SAR pide nombre **y** número sobre L 10,000 a consumidor final: el nombre sale del Hash o del
#   `cliente` sin RTN; un String sin cliente no basta.
# - No abre transacción propia de nivel superior: la serie avanza en un savepoint dentro de la transacción
#   del llamador (pos), y si algo falla no queda factura ni número consumido.
# - No crea pagos ni toca el kardex (eso lo hace quien llama: pos en la venta, fiscal en la nota de crédito).
# - Todo rechazo llega como Facturacion::Error con un mensaje para el usuario.
class Facturacion::Emision
  TIPOS = %i[factura nota_credito].freeze
  TIPO_IDENTIFICACION = "DNI"

  attr_reader :sesion_caja, :usuario

  def initialize(sesion_caja:, usuario:)
    @sesion_caja = sesion_caja
    @usuario = usuario
  end

  def emitir!(tipo: :factura, lineas:, cliente: nil, cliente_identidad: nil, referencia: nil, motivo: nil)
    tipo = tipo.to_sym
    raise ArgumentError, "tipo de documento no soportado: #{tipo.inspect} (#{TIPOS.join(", ")})" unless TIPOS.include?(tipo)
    raise ArgumentError, "solo una nota de crédito lleva referencia" if tipo == :factura && referencia

    @tipo = tipo
    ActsAsTenant.with_tenant(sesion_caja.empresa) { emitir(lineas:, cliente:, cliente_identidad:, referencia:, motivo:) }
  end

  private
    # Con el tenant de la sesión. Los rescates van fuera de la serie: cuando llegan aquí, el savepoint
    # de la emisión ya se deshizo (ni factura ni número consumido).
    def emitir(lineas:, cliente:, cliente_identidad:, referencia:, motivo:)
      verificar_sesion!
      lineas = normalizar(lineas)
      verificar_cliente!(cliente)
      verificar_nota!(cliente, referencia, motivo) if nota?

      store = Facturacion::InvoicehnStore.new(
        empresa: empresa,
        contexto: Facturacion::Contexto.new(sesion_caja:, usuario:, cliente:, referencia:, lineas:)
      )
      issuance = Invoicehn::Issuance.new(store: store, sequence: Facturacion::InvoicehnSequence.new(empresa:),
                                         ledger: Facturacion::InvoicehnLedger.new)
      issuance.issue(
        customer: adquirente(cliente, cliente_identidad), line_items: lineas.map { |l| linea_invoicehn(l) },
        identifier: caja.identificador(@tipo), issue_date: Date.current, prices_include_isv: true,
        reference: referencia&.numero, motivo: (motivo.to_s.strip if nota?)
      )
      store.ultima_factura
    rescue Invoicehn::Error => error
      raise Facturacion::Error, mensaje_de(error)
    rescue ActiveRecord::RecordInvalid => error
      raise Facturacion::Error, "No se pudo guardar el documento: #{error.record.errors.full_messages.to_sentence}"
    end

    def empresa = sesion_caja.empresa
    def caja = sesion_caja.caja
    def nota? = @tipo == :nota_credito
    def documento = nota? ? "la nota de crédito" : "la factura"

    def verificar_sesion!
      return if sesion_caja.persisted? && SesionCaja.abierta.exists?(sesion_caja.id)

      raise Facturacion::Error, "#{caja.nombre} no tiene una sesión abierta: abra la caja antes de facturar."
    end

    def normalizar(lineas)
      lineas = Array(lineas)
      raise Facturacion::Error, "#{documento.capitalize} no tiene productos." if lineas.empty?

      lineas.map do |linea|
        producto = linea.fetch(:producto)
        raise ArgumentError, "el producto #{producto&.id.inspect} no es de #{empresa.nombre_visible}" unless producto&.empresa_id == empresa.id

        { producto: producto,
          cantidad_milesimas: entero!(linea.fetch(:cantidad_milesimas), :cantidad_milesimas),
          precio_unit_centavos: entero!(linea.fetch(:precio_unit_centavos) { producto.precio_centavos }, :precio_unit_centavos),
          descuento_centavos: entero!(linea.fetch(:descuento_centavos, 0) || 0, :descuento_centavos),
          costo_unit_centavos: entero!(linea[:costo_unit_centavos] || producto.costo_centavos, :costo_unit_centavos),
          descripcion: linea[:descripcion].presence || producto.nombre,
          tratamiento: tratamiento!(linea[:tipo_isv], producto) }
      end
    end

    # La tarifa de ISV de la línea: la indicada ("g15", "g18", "exento", "exonerado") o la del producto.
    def tratamiento!(tipo_isv, producto)
      return producto.tratamiento_isv if tipo_isv.blank?

      Facturacion::InvoicehnStore::TIPO_ISV.key(tipo_isv.to_s) or raise ArgumentError, "tipo_isv no soportado: #{tipo_isv.inspect}"
    end

    # Dinero y cantidades son Integer (centavos y milésimas); un Float es un error de programación.
    def entero!(valor, campo)
      raise ArgumentError, "#{campo} debe ser Integer, se recibió #{valor.class}" unless valor.is_a?(Integer)

      valor
    end

    def verificar_cliente!(cliente)
      return if cliente.nil?
      raise ArgumentError, "el cliente no es de #{empresa.nombre_visible}" unless cliente.empresa_id == empresa.id
      return unless cliente.tipo_exonerado?

      raise Facturacion::Error, "La venta a clientes exonerados todavía no está disponible."
    end

    # Notas de crédito: el Reglamento (Art. 26 num. 1-2) pide nombre y RTN del adquirente, y la devolución
    # a consumidor final sin RTN está bloqueada (docs/DECISIONES.md) hasta hablar con el contador del piloto.
    def verificar_nota!(cliente, referencia, motivo)
      if cliente&.rtn.blank?
        raise Facturacion::Error,
              "Una nota de crédito necesita el nombre y el RTN del cliente: a consumidor final sin RTN no se puede " \
              "emitir. Si la factura tiene un error, anúlela."
      end
      raise Facturacion::Error, "Indique la factura a la que se aplica la nota de crédito." if referencia.nil?
      unless referencia.is_a?(Factura) && referencia.empresa_id == empresa.id && referencia.factura?
        raise Facturacion::Error, "La nota de crédito solo se aplica a una factura (01) de #{empresa.nombre_visible}."
      end
      raise Facturacion::Error, "La factura #{referencia.numero} está anulada: no admite nota de crédito." if referencia.anulada?
      raise Facturacion::Error, "Indique el motivo de la nota de crédito." if motivo.to_s.strip.empty?
    end

    def adquirente(cliente, identidad)
      if cliente&.rtn.present?
        return Invoicehn::Customer::Taxpayer.new(name: cliente.nombre, rtn: cliente.rtn)
      end

      datos = identidad.is_a?(Hash) ? identidad.to_h.symbolize_keys : { numero: identidad }
      numero = datos[:numero].to_s.strip
      Invoicehn::Customer::ConsumidorFinal.new(
        name: datos[:nombre].presence || cliente&.nombre,
        identification_type: (datos[:tipo].presence || TIPO_IDENTIFICACION if numero.present?),
        identification_number: numero
      )
    end

    def linea_invoicehn(linea)
      Invoicehn::LineItem.new(
        description: linea[:descripcion],
        quantity: Cantidad.a_rational(linea[:cantidad_milesimas]),
        unit_price: Invoicehn::Money.new(Rational(linea[:precio_unit_centavos], 100)),
        discount: Invoicehn::Money.new(Rational(linea[:descuento_centavos], 100)),
        treatment: linea[:tratamiento]
      )
    end

    def mensaje_de(error)
      case error
      when Invoicehn::NoAuthorization, Invoicehn::AuthorizationExpired, Invoicehn::RangeExhausted
        mensaje_sin_cai
      when Invoicehn::ComplianceError
        mensaje_de_cumplimiento(error)
      when Invoicehn::DocumentNotFound
        "La factura de referencia no está registrada en el sistema."
      else
        "No se pudo emitir #{documento}: #{error.message}"
      end
    end

    # "CAI vencido o agotado": la caja no puede facturar hasta que el administrador registre el nuevo CAI.
    # El mismo texto que muestra el aviso de Facturacion::SaludCai.
    def mensaje_sin_cai = Facturacion::SaludCai.new(caja: caja, tipo: @tipo).mensaje_bloqueo

    def mensaje_de_cumplimiento(error)
      error.violations.map do |violacion|
        case violacion.article
        when "Art. 11 num. 2"
          "La venta pasa de L 10,000.00 a consumidor final: ingrese el nombre y el número de identidad del cliente."
        when "Art. 26 num. 1 y 2"
          "Una nota de crédito necesita el nombre y el RTN del cliente."
        else
          violacion.to_s
        end
      end.uniq.join(" ")
    end
end
