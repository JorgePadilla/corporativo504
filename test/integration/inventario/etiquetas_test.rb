require "test_helper"

# Etiquetas de productos (prospecto llantera): de un producto y de una compra, en QR o Code 128 según la empresa.
class Inventario::EtiquetasTest < ActionDispatch::IntegrationTest
  include ComprasPruebasHelper

  test "N etiquetas de un producto, con o sin precio" do
    iniciar_sesion(usuarios(:bodeguero))

    get inventario_producto_etiquetas_path(productos(:arroz), cantidad: 3)
    assert_response :success
    assert_select "#etiquetas .etiqueta", 3
    assert_select ".etiqueta--qr.etiqueta--50x25 svg path", 3
    assert_select ".etiqueta__precio", count: 3, text: "L 21.50"
    assert_select "#boton-imprimir", /Imprimir 3 etiquetas/
    assert_includes response.body, "size: 50mm 25mm"

    get inventario_producto_etiquetas_path(productos(:arroz), cantidad: 1, precio: "0")
    assert_select ".etiqueta__precio", 0
  end

  test "la cantidad queda entre 1 y 200" do
    iniciar_sesion(usuarios(:admin))
    get inventario_producto_etiquetas_path(productos(:arroz), cantidad: "-5")
    assert_select "#etiquetas .etiqueta", 1
    get inventario_producto_etiquetas_path(productos(:arroz), cantidad: "99999999999999999999")
    assert_select "#etiquetas .etiqueta", 200
  end

  test "Code 128 y 100x50 si la empresa lo configuró; un código con ñ muestra el aviso sin romper la página" do
    empresas(:principal).update!(formato_etiqueta: "code128", tamano_etiqueta: "100x50")
    iniciar_sesion(usuarios(:admin))

    get inventario_producto_etiquetas_path(productos(:arroz))
    assert_select ".etiqueta--code128.etiqueta--100x50 svg rect", minimum: 10
    assert_includes response.body, "size: 100mm 50mm"

    con_tenant(empresas(:principal)) { productos(:frijol).update_columns(codigo: "FRIJOL-Ñ") }
    get inventario_producto_etiquetas_path(productos(:frijol))
    assert_response :success
    assert_select ".etiqueta__aviso", /Code 128 no puede llevar «Ñ»/
  end

  test "avisa los códigos que la pistola puede teclear mal" do
    iniciar_sesion(usuarios(:admin))
    get inventario_producto_etiquetas_path(productos(:frijol))
    assert_select "#aviso-codigos", /FRIJOL-LB/
    get inventario_producto_etiquetas_path(productos(:arroz))
    assert_select "#aviso-codigos", 0
  end

  test "las de una compra: una por unidad en UND, una por producto en LB, y se pueden cambiar" do
    iniciar_sesion(usuarios(:bodeguero))
    post inventario_compras_path, params: parametros_compra(bodega: bodegas(:centro), referencia: "F-ETQ-1",
                                                            lineas: [ [ productos(:arroz), "4", "17" ], [ productos(:frijol), "25.5", "20" ],
                                                                      [ productos(:arroz), "2", "17" ] ])
    compra = con_tenant(empresas(:principal)) { Compra.find_by!(referencia: "F-ETQ-1") }

    get inventario_compra_path(compra)
    assert_select "a[href=?]", inventario_compra_etiquetas_path(compra), text: "Imprimir etiquetas"

    get inventario_compra_etiquetas_path(compra)
    assert_response :success
    assert_select "#cantidades_#{productos(:arroz).id}[value=?]", "6"
    assert_select "#cantidades_#{productos(:frijol).id}[value=?]", "1"
    assert_select "#etiquetas .etiqueta[data-codigo=?]", productos(:arroz).codigo, 6
    assert_select "#etiquetas .etiqueta", 7

    get inventario_compra_etiquetas_path(compra, cantidades: { productos(:arroz).id => "0", productos(:frijol).id => "2" })
    assert_select "#etiquetas .etiqueta", 2
    get inventario_compra_etiquetas_path(compra, cantidades: { productos(:arroz).id => "0", productos(:frijol).id => "0" })
    assert_select "#aviso-vacio"
    assert_select "#boton-imprimir[disabled]"
  end

  test "más de 500 en una compra no se dibujan: pide imprimir en tandas" do
    iniciar_sesion(usuarios(:admin))
    post inventario_compras_path, params: parametros_compra(bodega: bodegas(:centro), referencia: "F-ETQ-2",
                                                            lineas: [ [ productos(:arroz), "200", "17" ], [ productos(:cerveza), "200", "20" ],
                                                                      [ productos(:frijol), "1", "20" ] ])
    compra = con_tenant(empresas(:principal)) { Compra.find_by!(referencia: "F-ETQ-2") }
    get inventario_compra_etiquetas_path(compra, cantidades: { productos(:frijol).id => "200" })
    assert_select "#aviso-excedido", /600 etiquetas/
    assert_select "#etiquetas", 0
  end

  test "productos y compras de otra empresa: 404" do
    iniciar_sesion(usuarios(:admin))
    get inventario_producto_etiquetas_path(productos(:clavos))
    assert_response :not_found

    compra_b = con_tenant(empresas(:secundaria)) do
      Compra.create!(bodega: bodegas(:segunda), proveedor: "Proveedor de la Segunda", referencia: "B-ETQ")
    end
    get inventario_compra_etiquetas_path(compra_b)
    assert_response :not_found

    get inventario_producto_etiquetas_path(productos(:arroz))
    assert_respuesta_aislada(productos(:clavos).nombre, productos(:clavos).codigo, empresas(:secundaria).razon_social)
  end

  test "el cajero no imprime etiquetas ni ve el enlace; el supervisor sí" do
    iniciar_sesion(usuarios(:cajero))
    get inventario_producto_etiquetas_path(productos(:arroz))
    assert_response :forbidden
    get inventario_productos_path
    assert_select "a", text: "Etiquetas", count: 0

    iniciar_sesion(usuarios(:supervisor))
    get inventario_productos_path
    assert_select "a[href=?]", inventario_producto_etiquetas_path(productos(:arroz)), text: "Etiquetas"
    get inventario_producto_etiquetas_path(productos(:arroz))
    assert_response :success
  end
end
