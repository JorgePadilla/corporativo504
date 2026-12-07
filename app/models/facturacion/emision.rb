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
#   `cliente` sin RTN; un String sin cliente no basta. Un DNI tiene 13 dígitos (se guarda sin guiones).
# - Quién emite: un usuario activo con membresía activa en la empresa de la sesión y permiso `vender`
#   (`emitir_notas_credito` en una nota). Solo en su propia sesión de caja, salvo los roles con
#   `operar_cajas_tienda` (admin y supervisor), que operan cualquier caja de su tienda.
# - Una factura no lleva productos inactivos; una nota sí puede devolverlos (se desactivaron después).
# - Nota de crédito: al mismo cliente (RTN) de la factura, nunca sobre una factura a consumidor final,
#   solo productos de la factura y sin pasar lo facturado (cantidad por producto y total), contando las
#   notas ya emitidas. Sin precio, la línea de la nota usa el precio facturado y la parte del descuento
#   que le toca (no el precio actual del catálogo).
# - No abre transacción propia de nivel superior: la serie avanza en un savepoint dentro de la transacción
#   del llamador (pos), y si algo falla no queda factura ni número consumido.
# - No crea pagos ni toca el kardex (eso lo hace quien llama: pos en la venta, fiscal en la nota de crédito).
# - Todo rechazo llega como Facturacion::Error con un mensaje para el usuario.
class Facturacion::Emision
  TIPOS = %i[factura nota_credito].freeze
  TIPO_IDENTIFICACION = "DNI"
  SIN_SUMAS = { cantidad: 0, descuento: 0 }.freeze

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
    # Con el tenant de la sesión.
    def emitir(lineas:, cliente:, cliente_identidad:, referencia:, motivo:)
      verificar_sesion!
      verificar_usuario!
      verificar_cliente!(cliente)
      verificar_nota!(cliente, referencia, motivo) if nota?
      lineas = normalizar(lineas, referencia)
      customer = adquirente(cliente, cliente_identidad)
      return emitir_con_invoicehn(lineas:, cliente:, customer:, referencia:, motivo:) unless nota?

      # El saldo de la factura se lee y se respeta dentro de la transacción que guarda la nota (con el
      # candado de escritura): dos notas a la vez no devuelven dos veces lo mismo. Si la nota pasa del
      # saldo, el savepoint se deshace: ni nota ni número 06 consumido.
      Factura.transaction(requires_new: true) do
        verificar_saldo!(referencia, lineas)
        emitir_con_invoicehn(lineas:, cliente:, customer:, referencia:, motivo:).tap { |nota| verificar_total!(referencia, nota) }
      end
    end

    # Los rescates van fuera de la serie: cuando llegan aquí, el savepoint de la emisión ya se deshizo
    # (ni factura ni número consumido).
    def emitir_con_invoicehn(lineas:, cliente:, customer:, referencia:, motivo:)
      store = Facturacion::InvoicehnStore.new(
        empresa: empresa,
        contexto: Facturacion::Contexto.new(sesion_caja:, usuario:, cliente:, referencia:, lineas:)
      )
      issuance = Invoicehn::Issuance.new(store: store, sequence: Facturacion::InvoicehnSequence.new(empresa:),
                                         ledger: Facturacion::InvoicehnLedger.new)
      issuance.issue(
        customer: customer, line_items: lineas.map { |l| linea_invoicehn(l) },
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

    # La autorización primaria está en Pundit (FacturaPolicy en los controladores); esto es el respaldo
    # para quien llama a la emisión directamente.
    def verificar_usuario!
      membresia = usuario && Membresia.activas.find_by(usuario_id: usuario.id, empresa_id: empresa.id)
      permiso = nota? ? :emitir_notas_credito : :vender
      unless usuario&.activo? && membresia && Permisos.permite?(membresia.rol, permiso)
        raise Facturacion::Error,
              "#{usuario&.nombre || "Este usuario"} no tiene permiso para emitir #{documento} en #{empresa.nombre_visible}."
      end
      return if sesion_caja.usuario_id == usuario.id || Permisos.permite?(membresia.rol, :operar_cajas_tienda)

      raise Facturacion::Error, "La sesión abierta de #{caja.nombre} es de otro usuario: abra su propia caja para facturar."
    end

    def normalizar(lineas, referencia)
      lineas = Array(lineas)
      raise Facturacion::Error, "#{documento.capitalize} no tiene productos." if lineas.empty?

      lineas = lineas.map do |linea|
        producto = linea.fetch(:producto)
        raise ArgumentError, "el producto #{producto&.id.inspect} no es de #{empresa.nombre_visible}" unless producto&.empresa_id == empresa.id
        # Una nota sí devuelve un producto que se desactivó después de la venta.
        raise Facturacion::Error, "#{producto.nombre} está inactivo: no se puede facturar." unless nota? || producto.activo?

        { producto: producto,
          cantidad_milesimas: entero!(linea.fetch(:cantidad_milesimas), :cantidad_milesimas),
          precio_unit_centavos: linea[:precio_unit_centavos],
          descuento_centavos: linea[:descuento_centavos],
          costo_unit_centavos: entero!(linea[:costo_unit_centavos] || producto.costo_centavos, :costo_unit_centavos),
          descripcion: linea[:descripcion].presence || producto.nombre,
          tratamiento: tratamiento!(linea[:tipo_isv], producto) }
      end
      nota? ? precios_de_la_factura(lineas, referencia) : precios_del_catalogo(lineas)
    end

    # La tarifa de ISV de la línea: la indicada ("g15", "g18", "exento", "exonerado") o la del producto.
    def tratamiento!(tipo_isv, producto)
      return producto.tratamiento_isv if tipo_isv.blank?

      Facturacion::InvoicehnStore::TIPO_ISV.key(tipo_isv.to_s) or raise ArgumentError, "tipo_isv no soportado: #{tipo_isv.inspect}"
    end

    def precios_del_catalogo(lineas)
      lineas.map do |linea|
        linea.merge(precio_unit_centavos: entero!(linea[:precio_unit_centavos] || linea[:producto].precio_centavos, :precio_unit_centavos),
                    descuento_centavos: entero!(linea[:descuento_centavos] || 0, :descuento_centavos))
      end
    end

    # En una nota se devuelve lo que se cobró: el precio de la factura (el del catálogo pudo cambiar) y la
    # parte del descuento que corresponde a lo devuelto, proporcional y acumulada (la misma regla que
    # Facturacion::NotaCredito::Linea#descuento_para): las notas sucesivas nunca pasan del descuento de la factura y
    # la que completa lo facturado lleva exacto lo que quede.
    def precios_de_la_factura(lineas, referencia)
      facturado = referencia.facturado_por_producto
      devuelto = referencia.devuelto_por_producto
      lineas.map do |linea|
        producto = linea[:producto]
        vendido = facturado.fetch(producto.id, SIN_SUMAS)
        precio = linea[:precio_unit_centavos] || referencia.precio_facturado_centavos(producto) || producto.precio_centavos
        descuento = linea[:descuento_centavos] ||
                    descuento_proporcional(linea, vendido, devuelto.fetch(producto.id, SIN_SUMAS), precio_propio: linea[:precio_unit_centavos])
        linea.merge(precio_unit_centavos: entero!(precio, :precio_unit_centavos),
                    descuento_centavos: entero!(descuento, :descuento_centavos))
      end
    end

    def descuento_proporcional(linea, vendido, ya_devuelto, precio_propio:)
      return 0 if precio_propio || vendido[:cantidad].zero? || vendido[:descuento].zero?

      restante = [ vendido[:descuento] - ya_devuelto[:descuento], 0 ].max
      acumulado = Rational(vendido[:descuento] * (ya_devuelto[:cantidad] + linea[:cantidad_milesimas]), vendido[:cantidad]).round
      (acumulado - ya_devuelto[:descuento]).clamp(0, restante)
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
    # Bloqueada también si se escoge otro cliente con RTN: la nota va al mismo adquirente de la factura.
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

      if referencia.cliente_rtn.blank?
        raise Facturacion::Error,
              "La factura #{referencia.numero} se emitió a consumidor final sin RTN: la devolución está bloqueada. " \
              "Si la factura tiene un error, anúlela."
      end
      return if solo_digitos(cliente.rtn) == solo_digitos(referencia.cliente_rtn)

      raise Facturacion::Error, "El cliente de la nota de crédito (RTN #{cliente.rtn}) no es el de la factura " \
                                "#{referencia.numero} (RTN #{referencia.cliente_rtn})."
    end

    # Cada producto devuelto está en la factura y no se devuelve más de lo facturado, sumando las notas ya
    # emitidas. Dentro de la transacción de la nota.
    def verificar_saldo!(referencia, lineas)
      facturado = referencia.facturado_por_producto
      devuelto = referencia.devuelto_por_producto
      lineas.group_by { |linea| linea[:producto] }.each do |producto, del_producto|
        vendido = facturado.fetch(producto.id, SIN_SUMAS)[:cantidad]
        raise Facturacion::Error, "#{producto.nombre} no está en la factura #{referencia.numero}." if vendido.zero?

        pedido = del_producto.sum { |linea| linea[:cantidad_milesimas] }
        saldo = vendido - devuelto.fetch(producto.id, SIN_SUMAS)[:cantidad]
        next if pedido <= saldo

        raise Facturacion::Error,
              "De #{producto.nombre} quedan #{Cantidad.formatear(saldo, unidad: producto.unidad)} por devolver de la " \
              "factura #{referencia.numero}; la nota pide #{Cantidad.formatear(pedido, unidad: producto.unidad)}."
      end
    end

    # El total de la nota (calculado por invoicehn) más las notas anteriores no pasa del total de la factura.
    def verificar_total!(referencia, nota)
      saldo = referencia.saldo_devolvible_centavos(excepto: nota.id)
      return if nota.total_centavos <= saldo

      raise Facturacion::Error,
            "La nota de crédito (#{Dinero.lempiras(nota.total_centavos)}) pasa de lo que queda por devolver de la " \
            "factura #{referencia.numero} (#{Dinero.lempiras([ saldo, 0 ].max)})."
    end

    def solo_digitos(texto) = texto.to_s.gsub(/\D/, "")

    def adquirente(cliente, identidad)
      if cliente&.rtn.present?
        return Invoicehn::Customer::Taxpayer.new(name: cliente.nombre, rtn: cliente.rtn)
      end

      datos = identidad.is_a?(Hash) ? identidad.to_h.symbolize_keys : { numero: identidad }
      numero = datos[:numero].to_s.strip
      tipo = (datos[:tipo].presence || TIPO_IDENTIFICACION if numero.present?)
      numero = dni!(numero) if tipo == TIPO_IDENTIFICACION
      Invoicehn::Customer::ConsumidorFinal.new(
        name: datos[:nombre].presence || cliente&.nombre, identification_type: tipo, identification_number: numero
      )
    end

    # DNI hondureño: 13 dígitos (se aceptan guiones y espacios, 0801-1990-12345). Se guarda solo con dígitos.
    def dni!(numero)
      digitos = numero.delete(" -")
      return digitos if digitos.match?(/\A\d{13}\z/)

      raise Facturacion::Error, "El número de identidad (DNI) debe tener 13 dígitos, por ejemplo 0801-1990-12345."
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
    # Si un CAI vigente empieza después del siguiente número de la serie (p. ej. 501..1000 porque 1..500
    # se usaron en otro sistema, o 1..300 agotado y llegó 401..1400), la numeración de la caja no lo alcanza:
    # se ajusta en la administración (Admin::AjusteNumeracion).
    def mensaje_sin_cai
      identificador = caja.identificador(@tipo)
      rangos = CaiRango.where(caja: caja, tipo_documento: @tipo).activos
      vigentes = rangos.vigentes.order(:rango_inicial).to_a
      siguiente = SerieDocumento.ultimo_numero(caja, @tipo) + 1
      if (rango = vigentes.find { |vigente| siguiente < vigente.rango_inicial })
        return "No se puede emitir #{documento} en #{caja.nombre} (#{identificador}): el siguiente número " \
               "(#{siguiente}) está antes del rango de su CAI vigente (#{rango.rango_inicial} a #{rango.rango_final}). " \
               "El administrador debe ajustar la numeración de la caja en Administración › Rangos CAI " \
               "(«Ajustar numeración» en el CAI que otorgó el SAR)."
      end

      motivo =
        if rangos.none?
          "no tiene un CAI registrado"
        elsif vigentes.none?
          "su CAI venció el #{rangos.maximum(:fecha_limite).strftime("%d/%m/%Y")}"
        else
          "el rango de su CAI se agotó"
        end
      "No se puede emitir #{documento} en #{caja.nombre} (#{identificador}): #{motivo}. " \
        "El administrador debe registrar el nuevo CAI que otorgue el SAR."
    end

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
