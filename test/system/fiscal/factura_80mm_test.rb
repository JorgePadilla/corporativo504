require "application_system_test_case"

# Criterio "Factura de 80 mm: Impresión en impresora térmica de 80 mm → Legible; pasa invoicehn validate! y muestra
# los datos del Art. 10 (emisor, CAI, rango, fecha límite, destino de ejemplares)". La página de impresión
# (fiscal_imprimir_factura_path, layout print) en Chrome: 80 mm, negro sobre blanco y window.print() al cargar.
class FiscalFactura80mmTest < ApplicationSystemTestCase
  setup do
    @empresa = empresas(:principal)
    @sesion = sesiones_caja(:abierta)
  end

  # La consola del navegador se comparte entre pruebas (JavascriptTest la revisa): el 403 a propósito de la prueba
  # de acceso denegado no debe llegarle.
  teardown do
    page.driver.browser.logs.get(:browser)
  end

  def emitir!(tipo: :factura, **opciones)
    Facturacion::Emision.new(sesion_caja: @sesion, usuario: usuarios(:cajero)).emitir!(tipo: tipo, **opciones)
  end

  def estilo(selector, propiedad)
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).#{propiedad}")
  end

  test "factura de 80 mm: legible, pasa validate! y muestra los datos del Art. 10; abre el diálogo de impresión" do
    factura = emitir!(lineas: [ { producto: productos(:arroz), cantidad_milesimas: 2_000, descuento_centavos: 300 },
                                { producto: productos(:cerveza), cantidad_milesimas: 1_000 },
                                { producto: productos(:frijol), cantidad_milesimas: 1_500 } ])
    con_tenant(@empresa) do
      factura.pagos.create!(forma: :efectivo, monto_centavos: factura.total_centavos,
                            efectivo_recibido_centavos: 20_000, vuelto_centavos: 20_000 - factura.total_centavos)
    end
    documento = factura.documento_fiscal
    documento.validate! # el mismo documento que se imprime pasa la validación de invoicehn
    autorizacion = documento.authorization

    iniciar_sesion(usuarios(:cajero))
    visit fiscal_imprimir_factura_path(factura)

    # window.print() se pidió al cargar (la impresora térmica la escoge el diálogo del navegador).
    assert_selector "body[data-impresion='pedida']", visible: :all
    assert_no_selector "#errores-validacion"

    within "#emisor" do # Art. 10 num. 1: los 7 datos del emisor
      assert_text "PULPERÍA LA PRINCIPAL"
      assert_text "Comercial La Principal, S. de R.L."
      assert_text "RTN: 0801-9012-345678"
      assert_text "Casa matriz: Col. Palmira, Tegucigalpa M.D.C."
      assert_text "Tel.: 2222-3333"
      assert_text "facturas@laprincipal.hn"
    end
    within "#documento" do # Art. 10 num. 2 y 7
      assert_text "FACTURA"
      assert_text "No. 000-001-01-00000001"
      assert_text "Fecha de emisión: #{Date.current.strftime("%d/%m/%Y")}"
      assert_no_text "ANULADA"
    end
    within "#autorizacion" do # Art. 10 num. 3, 4 y 5
      assert_text "CAI: #{cai_rangos(:caja1_factura).cai}"
      assert_text "Rango autorizado:"
      assert_text "000-001-01-00000001 al"
      assert_text "000-001-01-00005000"
      assert_text "Fecha límite de emisión: #{autorizacion.limit_date.strftime("%d/%m/%Y")}"
    end
    within("#cliente") { assert_text "Cliente: CONSUMIDOR FINAL" }
    within "#detalle" do
      assert_text "Arroz Progreso 1 lb"
      assert_text "2 x 21.50"
      assert_text "Descuento: -3.00"
      assert_text "Frijol rojo (libra)"
      assert_text "1.5 x 28.00"
    end
    within "#resumen" do # Art. 11 desglose, Art. 10 num. 10 descuentos
      assert_text "Importe exento:"
      assert_text "Importe gravado 15%:"
      assert_text "Importe gravado 18%:"
      assert_text "Descuentos y rebajas otorgados:"
      assert_text "ISV 15%:"
      assert_text "ISV 18%:"
      assert_text "TOTAL: #{documento.total}"
    end
    assert_equal "L 112.00", documento.total.to_s
    assert_selector "#total-en-letras", text: documento.total_in_words
    within("#pagos") { assert_text "Vuelto:" }
    within "#pie" do # Art. 10 num. 6: destino de los ejemplares
      assert_text "Original: Cliente"
      assert_text "Copia: Obligado tributario emisor"
    end

    # 80 mm, negro sobre blanco, letra legible.
    ancho = page.evaluate_script("document.body.getBoundingClientRect().width")
    assert_in_delta 302, ancho, 3, "80 mm son ~302 px"
    assert_equal "rgb(0, 0, 0)", estilo("body", "color")
    assert_equal "rgb(255, 255, 255)", estilo("body", "backgroundColor")
    assert_operator estilo("#detalle", "fontSize").to_f, :>=, 11
    assert_includes page.html, "size: 80mm auto"
    assert_empty page.driver.browser.logs.get(:browser).select { |entrada| entrada.level == "SEVERE" }.map(&:message)

    # El botón de la pantalla también imprime, y no sale en el papel.
    page.execute_script("window.__impresiones = 0; window.print = function () { window.__impresiones += 1; };")
    click_on "Imprimir"
    assert_equal 1, page.evaluate_script("window.__impresiones")
    assert_equal "none", page.evaluate_script(<<~JS)
      (() => { for (const regla of [...document.styleSheets].flatMap(h => [...h.cssRules])) {
        if (regla.media && regla.media.mediaText === "print") return regla.cssRules[0].style.display; } })()
    JS
  end

  test "nota de crédito de 80 mm: referencia, motivo, firma de quien recibe y su destino de ejemplares" do
    cliente = con_tenant(@empresa) { Cliente.create!(nombre: "Distribuidora del Norte, S.A.", rtn: "05019005123499") }
    factura = emitir!(cliente: cliente, lineas: [ { producto: productos(:arroz), cantidad_milesimas: 3_000 } ])
    nota = Facturacion::NotaCredito.new(factura: factura, sesion_caja: @sesion, usuario: usuarios(:supervisor))
                                   .emitir!(cantidades: { "#{productos(:arroz).id}-2150" => 1_000 }, motivo: "Bolsa rota")
    nota.documento_fiscal.validate!

    iniciar_sesion(usuarios(:supervisor))
    visit fiscal_imprimir_factura_path(nota)

    assert_selector "body[data-impresion='pedida']", visible: :all
    within("#documento") { assert_text "NOTA DE CRÉDITO" }
    within("#documento") { assert_text "No. 000-001-06-00000001" }
    within("#autorizacion") { assert_text "CAI: #{cai_rangos(:caja1_nota_credito).cai}" }
    within "#cliente" do
      assert_text "Cliente: Distribuidora del Norte, S.A."
      assert_text "RTN: 0501-9005-123499"
    end
    within "#referencia" do
      assert_text "Documento al que se aplica la nota"
      assert_text factura.numero
      assert_text "CAI: #{cai_rangos(:caja1_factura).cai}"
      assert_text "Motivo: Bolsa rota"
    end
    within "#pie" do
      assert_text "Recibido por (nombres y apellidos):"
      assert_text "Firma:"
      assert_text "Original: Cliente"
      assert_text "Copia: Obligado Tributario"
    end
    within("#pagos") { assert_text "Devuelto (efectivo):" }
  end

  test "la anulada se imprime con la leyenda ANULADA" do
    factura = emitir!(lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ])
    Facturacion::Anulacion.new(factura: factura, usuario: usuarios(:supervisor)).anular!(motivo: "Precio equivocado")

    iniciar_sesion(usuarios(:supervisor))
    visit fiscal_imprimir_factura_path(factura, imprimir: 0)
    within("#documento") { assert_selector "#leyenda-anulada", text: "ANULADA" }
    within("#pie") { assert_text "ANULADA el #{Date.current.strftime("%d/%m/%Y")}: Precio equivocado" }
    assert_no_selector "body[data-impresion='pedida']", visible: :all
  end

  test "llegando por Turbo (como el redirect de pos después de cobrar) también abre el diálogo de impresión" do
    factura = emitir!(lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ])
    iniciar_sesion(usuarios(:cajero))
    visit fiscal_factura_path(factura)
    assert_selector "#imprimir-factura"
    page.execute_script("Turbo.visit(#{fiscal_imprimir_factura_path(factura).to_json})")
    assert_selector "#factura-80mm"
    assert_selector "body[data-impresion='pedida']", visible: :all
  end

  test "el cajero no reimprime facturas de otros turnos" do
    sesion_caja2 = con_tenant(@empresa) { SesionCaja.create!(caja: cajas(:caja2), usuario: usuarios(:admin)) }
    ajena = Facturacion::Emision.new(sesion_caja: sesion_caja2, usuario: usuarios(:admin))
                                .emitir!(tipo: :factura, lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ])
    iniciar_sesion(usuarios(:cajero))
    visit fiscal_imprimir_factura_path(ajena)
    assert_text "Acceso denegado"
    assert_no_selector "#factura-80mm"
  end
end
