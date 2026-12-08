require "test_helper"

# Conteo físico de punta a punta por HTTP: abrir, escanear (JSON), corregir, cerrar, ver y exportar las diferencias,
# aplicar (admin) y la tarjeta del Panel.
class ConteosFlujoTest < ActionDispatch::IntegrationTest
  include InventarioPruebasHelper
  include ConteosPruebasHelper

  JSON_HEADERS = { "Accept" => "application/json" }.freeze

  setup do
    @centro = bodegas(:centro)
    kardex!(@centro, productos(:arroz), :compra, 10_000, costo_unit_centavos: 1_700)
    kardex!(@centro, productos(:cerveza), :compra, 5_000, costo_unit_centavos: 2_200)
  end

  test "bodeguero abre, escanea y corrige; admin aplica; el kardex queda con los ajustes" do
    iniciar_sesion(usuarios(:bodeguero))
    get new_inventario_conteo_path
    assert_response :success
    assert_select "select[name='inventario_conteo_apertura[bodega_id]'] option", text: "Bodega Centro · Tienda Centro"

    post inventario_conteos_path, params: { inventario_conteo_apertura: { bodega_id: @centro.id, nota: "Conteo semanal" } }
    conteo = sin_tenant { ConteoInventario.order(:id).last }
    assert_redirected_to inventario_conteo_path(conteo)
    follow_redirect!
    assert_select "h1", text: /Conteo CONTEO-#{conteo.id} · Bodega Centro/
    assert_select "#escanear[data-inventario--escaner-target=campo]"
    assert_select "#conteo-en-curso[data-inventario--escaner-modo-value=conteo]"

    # Un segundo conteo en la misma bodega no se abre
    post inventario_conteos_path, params: { inventario_conteo_apertura: { bodega_id: @centro.id } }
    assert_response :unprocessable_entity
    assert_select "#errores", text: /ya tiene un conteo abierto \(CONTEO-#{conteo.id}\)/

    # Lecturas de la pistola (JSON)
    3.times { post inventario_conteo_lineas_path(conteo), params: { codigo: "7421000000017" }, headers: JSON_HEADERS }
    assert_response :success
    cuerpo = response.parsed_body
    assert_equal true, cuerpo["ok"]
    assert_equal 3_000, cuerpo["contado"]
    assert_equal 1, cuerpo["lineas"]
    assert_includes cuerpo["mensaje"], "Arroz Progreso 1 lb: +1 UND (van 3 UND)"
    assert_includes cuerpo["fila"], "linea-conteo-#{cuerpo["linea_id"]}"
    assert_includes cuerpo["fila"], "7421000000017"

    post inventario_conteo_lineas_path(conteo), params: { codigo: "FRIJOL-LB", cantidad: "2.5" }, headers: JSON_HEADERS
    assert_equal [ true, 2_500 ], response.parsed_body.values_at("ok", "contado")
    post inventario_conteo_lineas_path(conteo), params: { producto_id: productos(:cerveza).id, cantidad: "6" }, headers: JSON_HEADERS
    assert_equal 6_000, response.parsed_body["contado"]

    # Código desconocido: 422 con el motivo, nada se guarda
    post inventario_conteo_lineas_path(conteo), params: { codigo: "LL9999999XX" }, headers: JSON_HEADERS
    assert_response :unprocessable_entity
    assert_equal({ "ok" => false, "error" => "No hay un producto con el código LL9999999XX." }, response.parsed_body)

    # Sin JavaScript: el formulario normal suma y vuelve al conteo
    post inventario_conteo_lineas_path(conteo), params: { codigo: "7421000000017" }
    assert_redirected_to inventario_conteo_path(conteo)
    assert_equal 4_000, lineas_de(conteo)[productos(:arroz).id].contado_milesimas

    # Corrección manual de una línea
    linea_cerveza = lineas_de(conteo)[productos(:cerveza).id]
    patch inventario_conteo_linea_path(conteo, linea_cerveza), params: { cantidad: "4" }
    assert_redirected_to inventario_conteo_path(conteo)
    follow_redirect!
    assert_select "#notice", text: /Cerveza Salva Vida 355 ml: corregido a 4 UND/
    assert_select "#lineas-conteo tr[id^=linea-conteo]", count: 3
    patch inventario_conteo_linea_path(conteo, linea_cerveza), params: { cantidad: "abc" }, headers: JSON_HEADERS
    assert_response :unprocessable_entity
    assert_equal 4_000, linea_cerveza.reload.contado_milesimas

    # El bodeguero cierra pero no ve el botón de aplicar
    patch cerrar_inventario_conteo_path(conteo)
    assert_redirected_to inventario_conteo_path(conteo)
    follow_redirect!
    assert_select "#notice", text: /Conteo cerrado/
    assert_select "#diferencias-conteo tbody tr", count: 3
    assert_select "button", text: "Aplicar ajustes", count: 0
    assert_select "#pendiente-aplicar"
    patch aplicar_inventario_conteo_path(conteo)
    assert_response :forbidden

    # Lecturas después de cerrar se rechazan
    post inventario_conteo_lineas_path(conteo), params: { codigo: "7421000000017" }, headers: JSON_HEADERS
    assert_response :unprocessable_entity
    assert_includes response.parsed_body["error"], "ya no está abierto"

    cerrar_sesion
    iniciar_sesion(usuarios(:admin))
    get inventario_conteo_path(conteo)
    assert_select "button", text: "Aplicar ajustes"
    assert_difference -> { sin_tenant { MovimientoInventario.tipo_ajuste.where(referencia: conteo.referencia).count } }, 3 do
      patch aplicar_inventario_conteo_path(conteo)
    end
    assert_redirected_to inventario_conteo_path(conteo)
    follow_redirect!
    assert_select "#notice", text: /Conteo aplicado/
    assert_equal [ 4_000, 4_000, 2_500 ], [ existencia(@centro, productos(:arroz)), existencia(@centro, productos(:cerveza)),
                                            existencia(@centro, productos(:frijol)) ]

    # Doble envío del botón: no duplica
    assert_no_difference -> { sin_tenant { MovimientoInventario.count } } do
      patch aplicar_inventario_conteo_path(conteo)
    end
    follow_redirect!
    assert_select "#notice", text: /ya estaba aplicado/

    # El kardex muestra el ajuste con la referencia del conteo
    get inventario_producto_kardex_path(productos(:arroz), bodega_id: @centro.id)
    assert_includes response.body, conteo.referencia
  end

  test "reporte: filtros, aviso de ventas durante el conteo, Excel y PDF" do
    sin_tenant { productos(:arroz).update_columns(medida: "205/55R16") }
    conteo = abrir_conteo!(@centro, usuarios(:supervisor))
    contar!(conteo, "7421000000017", veces: 11)
    contar!(conteo, "7421000000024", veces: 5)
    kardex!(@centro, productos(:cerveza), :venta, -1_000)
    kardex!(@centro, productos(:cerveza), :compra, 1_000, costo_unit_centavos: 2_200)
    cerrar_conteo!(conteo)

    iniciar_sesion(usuarios(:supervisor))
    get inventario_conteo_path(conteo)
    assert_response :success
    assert_select "#aviso-ventas", text: /Hubo 1 venta en esta bodega mientras se contaba/
    assert_select "#diferencias-conteo tbody tr", count: 2
    assert_select "#resumen-conteo", text: /L 17.00/

    get inventario_conteo_path(conteo, solo_diferencia: "1")
    assert_select "#diferencias-conteo tbody tr", count: 1
    assert_select "#diferencias-conteo", text: /Arroz Progreso 1 lb/
    get inventario_conteo_path(conteo, medida: "205/55R16")
    assert_select "#diferencias-conteo tbody tr", count: 1

    get inventario_conteo_path(conteo, format: :xlsx, solo_diferencia: "1")
    assert_response :success
    assert_equal Mime[:xlsx].to_s, response.media_type
    assert_match(/conteo-#{conteo.id}-bodega-centro\.xlsx/, response.headers["Content-Disposition"])
    get inventario_conteo_path(conteo, format: :pdf)
    assert_response :success
    assert_equal "application/pdf", response.media_type
    assert response.body.start_with?("%PDF")
    get inventario_conteo_path(conteo, format: :json)
    assert_response :not_acceptable
  end

  test "cancelar desde abierto; el índice lista los conteos con su estado" do
    conteo = abrir_conteo!(@centro, usuarios(:bodeguero))
    contar!(conteo, "7421000000017")
    iniciar_sesion(usuarios(:bodeguero))
    get inventario_conteos_path
    assert_select "#conteos-abiertos", text: /CONTEO-#{conteo.id} sigue abierto en Bodega Centro/
    assert_no_difference -> { sin_tenant { MovimientoInventario.count } } do
      patch cancelar_inventario_conteo_path(conteo)
    end
    follow_redirect!
    assert_select "#conteo-cancelado"
    get inventario_conteos_path
    assert_select "#conteos", text: /Cancelado/
    assert_select "#conteos-abiertos", count: 0
    patch cerrar_inventario_conteo_path(conteo)
    follow_redirect!
    assert_select "#alert", text: /está cancelado: ya no se puede cerrar/
  end

  test "panel: último conteo por bodega, aviso si pasaron más de 7 días o nunca; menú con Conteos" do
    viejo = abrir_conteo!(@centro, usuarios(:bodeguero))
    cerrar_conteo!(viejo)
    sin_tenant { viejo.update_columns(cerrado_at: 9.days.ago) }
    abrir_conteo!(bodegas(:norte), usuarios(:bodeguero))

    iniciar_sesion(usuarios(:bodeguero))
    get root_path
    assert_select "#conteos-panel h2", text: "Último conteo por bodega"
    assert_select "#conteo-bodega-#{@centro.id}", text: /hace 9 días/
    assert_select "#conteo-bodega-#{@centro.id}", text: /Toca contar/
    assert_select "#conteo-bodega-#{bodegas(:norte).id}", text: /Nunca se ha contado/
    assert_select "#conteo-bodega-#{bodegas(:norte).id} a", text: "Conteo abierto"

    reciente = abrir_conteo!(@centro, usuarios(:bodeguero))
    cerrar_conteo!(reciente)
    get root_path
    assert_select "#conteo-bodega-#{@centro.id}", text: /Al día/

    get inventario_root_path
    assert_select "#menu-inventario a[href='#{inventario_conteos_path}']", text: "Conteos"

    # El cajero no ve la tarjeta ni el enlace
    cerrar_sesion
    iniciar_sesion(usuarios(:cajero))
    get root_path
    assert_select "#conteos-panel", count: 0
    get inventario_root_path
    assert_select "a[href='#{inventario_conteos_path}']", count: 0
  end
end
