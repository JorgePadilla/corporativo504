require "test_helper"

class PosCotizacionesTest < ActionDispatch::IntegrationTest
  setup do
    @empresa = empresas(:principal)
    @caja = cajas(:caja1)
  end

  def crear_cotizacion_http(caja = @caja, lineas: [ { producto_id: productos(:arroz).id, cantidad: "2", descuento: "" } ], **extra)
    post pos_caja_cotizaciones_path(caja), params: { lineas: lineas, **extra }
  end

  test "guardar cotización desde caja (incluso con CAI vencido), imprimir 80 mm y descargar PDF carta" do
    # Caja Norte tiene el CAI vencido: no puede facturar, pero sí guardar cotizaciones porque no usan CAI.
    con_tenant(@empresa) { SesionCaja.create!(caja: cajas(:caja_norte), usuario: usuarios(:admin)) }
    iniciar_sesion(usuarios(:admin))

    conteos_antes = sin_tenant { [ Factura.count, Pago.count, MovimientoInventario.count ] }
    crear_cotizacion_http(
      cajas(:caja_norte),
      lineas: [
        { producto_id: productos(:arroz).id, cantidad: "3", descuento: "" },
        { producto_id: productos(:cerveza).id, cantidad: "2", descuento: "5.00" }
      ],
      tipo_cliente: "rtn",
      cliente_documento: "0501-9005-123499",
      cliente_nombre: "Flota Élite 🚚, S.A.",
      dias_vigencia: "20",
      notas_cotizacion: "Entrega en plantel norte 🚀"
    )
    assert_equal conteos_antes, sin_tenant { [ Factura.count, Pago.count, MovimientoInventario.count ] }

    cotizacion = sin_tenant { Cotizacion.last }
    assert_redirected_to pos_venta_path(cajas(:caja_norte), cotizacion_lista: cotizacion.id)
    follow_redirect!
    assert_response :success
    assert_select "#cotizacion-lista-titulo", "Cotización guardada"
    assert_select "#cotizacion-lista-numero", "COT-000001"

    # Vista térmica de 80 mm: sin CAI y con leyenda SIN VALIDEZ FISCAL.
    get imprimir_pos_cotizacion_path(cotizacion)
    assert_response :success
    assert_select "#cotizacion-80mm"
    assert_select "#leyenda-no-fiscal", /SIN VALIDEZ FISCAL/
    refute_includes response.body, "Rango autorizado"
    refute_includes response.body, "CAI:"

    # PDF tamaño carta con sanitización WinAnsi (acentos + emoji sin romper Prawn).
    get pos_cotizacion_path(cotizacion, format: :pdf)
    assert_response :success
    assert_equal "application/pdf", response.media_type
    assert response.body.start_with?("%PDF-1.")
  end

  test "selector explícito Con RTN valida los 14 dígitos al cobrar y al cotizar" do
    iniciar_sesion(usuarios(:cajero))

    assert_no_difference(-> { sin_tenant { Factura.count } }) do
      post pos_cobros_path(@caja), params: {
        lineas: [ { producto_id: productos(:arroz).id, cantidad: "1", descuento: "" } ],
        forma: "efectivo",
        tipo_cliente: "rtn",
        cliente_documento: "",
        cliente_nombre: "Empresa sin RTN"
      }
    end
    assert_response :unprocessable_entity
    assert_select "#alert", /ingrese un RTN válido de 14 dígitos/

    assert_no_difference(-> { sin_tenant { Cotizacion.count } }) do
      crear_cotizacion_http(tipo_cliente: "rtn", cliente_documento: "0801199012345", cliente_nombre: "Con DNI")
    end
    assert_response :unprocessable_entity
    assert_select "#alert", /ingrese un RTN válido de 14 dígitos/
  end

  test "precargar cotización en caja, cobrarla como Factura 01 y cancelar cotización abierta" do
    iniciar_sesion(usuarios(:cajero))
    crear_cotizacion_http(
      lineas: [ { producto_id: productos(:frijol).id, cantidad: "2", descuento: "1.00" } ],
      tipo_cliente: "rtn",
      cliente_documento: "08019005123499",
      cliente_nombre: "Comercial del Sur, S.A."
    )
    cotizacion = sin_tenant { Cotizacion.last }

    # Precarga en la pantalla de caja.
    get pos_venta_path(@caja, cotizacion: cotizacion.id)
    assert_response :success
    assert_select "#cotizacion-activa", text: /COT-000001/
    assert_select "input#pos-cotizacion-id[value='#{cotizacion.id}']"

    # Cobro: consume CAI recién aquí y marca la cotización como facturada.
    assert_difference(-> { sin_tenant { Factura.count } }, 1) do
      post pos_cobros_path(@caja), params: {
        cotizacion_id: cotizacion.id.to_s,
        lineas: [ { producto_id: productos(:frijol).id, cantidad: "2", descuento: "1.00" } ],
        forma: "efectivo",
        efectivo_recibido: "100",
        tipo_cliente: "rtn",
        cliente_documento: "08019005123499",
        cliente_nombre: "Comercial del Sur, S.A."
      }
    end
    factura = sin_tenant { Factura.last }
    assert_redirected_to pos_venta_path(@caja, venta: factura.id)
    con_tenant(@empresa) { cotizacion.reload }
    assert cotizacion.estado_facturada?
    assert_equal factura.id, cotizacion.factura_id

    # Listado y detalle muestran la factura resultante.
    get pos_cotizaciones_path(estado: "facturada", q: "COT-1")
    assert_response :success
    assert_select "#cotizaciones", text: /COT-000001/
    assert_select "#cotizaciones", text: /000-001-01-00000001/

    get pos_cotizacion_path(cotizacion)
    assert_response :success
    assert_select "#estado-cotizacion", text: /000-001-01-00000001/

    # Cancelar una segunda cotización abierta.
    crear_cotizacion_http
    segunda = sin_tenant { Cotizacion.order(:id).last }
    post cancelar_pos_cotizacion_path(segunda)
    assert_redirected_to pos_cotizacion_path(segunda)
    assert sin_tenant { Cotizacion.find(segunda.id) }.estado_cancelada?
  end

  test "aislamiento entre empresas y restricción por rol" do
    cotizacion_ajena = con_tenant(empresas(:secundaria)) do
      Cotizacion.registrar!(
        tienda: tiendas(:segunda),
        caja: cajas(:caja_segunda),
        usuario: usuarios(:dueno),
        lineas: [ { producto: productos(:clavos), cantidad_milesimas: 1_000 } ],
        cliente_nombre: "Ferretería Secreta Ajena"
      )
    end

    iniciar_sesion(usuarios(:cajero))
    crear_cotizacion_http(cliente_nombre: "Cliente Propio Principal")

    get pos_cotizaciones_path
    assert_respuesta_aislada("Ferretería Secreta Ajena", productos(:clavos).nombre)

    get pos_cotizacion_path(cotizacion_ajena)
    assert_response :not_found
    get pos_cotizacion_path(cotizacion_ajena, format: :pdf)
    assert_response :not_found
    get imprimir_pos_cotizacion_path(cotizacion_ajena)
    assert_response :not_found
    post cancelar_pos_cotizacion_path(cotizacion_ajena)
    assert_response :not_found

    # Enviar cotizacion_id de otra empresa al cobrar se rechaza sin tocar nada.
    assert_no_difference(-> { sin_tenant { Factura.count } }) do
      post pos_cobros_path(@caja), params: {
        cotizacion_id: cotizacion_ajena.id.to_s,
        lineas: [ { producto_id: productos(:arroz).id, cantidad: "1", descuento: "" } ],
        forma: "efectivo"
      }
    end
    assert_response :unprocessable_entity
    assert sin_tenant { Cotizacion.find(cotizacion_ajena.id) }.estado_abierta?

    # Bodeguero no tiene acceso a cotizaciones.
    iniciar_sesion(usuarios(:bodeguero))
    propia = con_tenant(@empresa) { Cotizacion.first }
    get pos_cotizaciones_path
    assert_response :forbidden
    get pos_cotizacion_path(propia)
    assert_response :forbidden
    get imprimir_pos_cotizacion_path(propia)
    assert_response :forbidden
    post cancelar_pos_cotizacion_path(propia)
    assert_response :forbidden
    crear_cotizacion_http
    assert_response :forbidden
  end

  test "pantallas de cotizaciones cumplen contraste WCAG AA en texto pequeño" do
    tokens = Rails.root.join("app/assets/tailwind/application.css").read
                  .scan(/--color-([\w-]+):\s*(#\h{6})/).to_h
                  .merge("cyan-800" => "#005F78", "emerald-700" => "#007A55", "red-700" => "#C10007")
    luminancia = lambda do |hex|
      hex.delete("#").scan(/../).map { |c| c.to_i(16) / 255.0 }
         .map { |c| c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055)**2.4 }
         .zip([ 0.2126, 0.7152, 0.0722 ]).sum { |c, peso| c * peso }
    end
    contraste = lambda do |a, b|
      clara, oscura = [ luminancia.call(a), luminancia.call(b) ].sort.reverse
      (clara + 0.05) / (oscura + 0.05)
    end

    iniciar_sesion(usuarios(:cajero))
    crear_cotizacion_http(notas_cotizacion: "Nota de contraste")
    cotizacion = sin_tenant { Cotizacion.last }

    [ pos_cotizaciones_path, pos_cotizacion_path(cotizacion), pos_venta_path(@caja, cotizacion: cotizacion.id) ].each do |ruta|
      get ruta
      assert_response :success
      Nokogiri::HTML5(response.body).css("[class]").each do |elemento|
        clases = elemento["class"].split
        next unless clases.intersect?(%w[text-xs text-sm])

        token = clases.filter_map { |c| c[/\Atext-(.+)\z/, 1] }.find { |n| tokens.key?(n) }
        next unless token

        %w[superficie fondo].each do |base|
          valor = contraste.call(tokens[token], tokens[base])
          assert_operator valor, :>=, 4.5, "#{ruta}: text-#{token} sobre #{base} dio #{valor.round(2)}:1"
        end
      end
    end
  end
end
