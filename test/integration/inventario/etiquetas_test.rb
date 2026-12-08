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

  # --- Llantera, cliente 2: medida, condición, proveedor, costo en clave y tamaño por impresión ---

  def llanta!(**atributos)
    con_tenant(empresas(:principal)) do
      productos(:arroz).tap { |p| p.update!(medida: "205/55R16", condicion: "usada", costo_centavos: 175_000, **atributos) }
    end
  end

  def proveedor!(empresa, codigo, activo: true)
    con_tenant(empresas(empresa)) { Proveedor.create!(codigo: codigo, nombre: "Proveedor #{codigo}", activo: activo) }
  end

  test "la etiqueta lleva la medida grande y la marca USADA; el símbolo sigue siendo solo el código" do
    llanta!
    iniciar_sesion(usuarios(:bodeguero))
    get inventario_producto_etiquetas_path(productos(:arroz), cantidad: 2)
    assert_select ".etiqueta.etiqueta--con-medida", 2
    assert_select ".etiqueta__medida", count: 2, text: "205/55R16"
    assert_select ".etiqueta__condicion--usada", count: 2, text: "USADA"
    assert_select ".etiqueta__codigo", count: 2, text: productos(:arroz).codigo
    qr = Etiquetas::Qr.new(productos(:arroz).codigo).svg
    assert_equal 2, response.body.scan(qr).size

    # Sin medida ni condición, la etiqueta queda como antes.
    con_tenant(empresas(:principal)) { productos(:arroz).update!(medida: nil, condicion: nil) }
    get inventario_producto_etiquetas_path(productos(:arroz))
    assert_select ".etiqueta--con-medida", 0
    assert_select ".etiqueta__medida, .etiqueta__condicion, .etiqueta__extra", 0
    assert_select ".etiqueta__nombre", productos(:arroz).nombre
  end

  test "de una compra: el código del proveedor registrado; sin proveedor registrado no sale" do
    llanta!
    iniciar_sesion(usuarios(:bodeguero))
    post inventario_compras_path, params: parametros_compra(bodega: bodegas(:centro), referencia: "F-ETQ-PROV",
                                                            lineas: [ [ productos(:arroz), "2", "1750" ] ])
    compra = con_tenant(empresas(:principal)) { Compra.find_by!(referencia: "F-ETQ-PROV") }

    get inventario_compra_etiquetas_path(compra)
    assert_select ".etiqueta__extra", 0
    assert_select "#proveedor-compra", /no tiene un proveedor registrado/

    proveedor = proveedor!(:principal, "DLN")
    con_tenant(empresas(:principal)) { compra.update!(proveedor_registrado: proveedor) }
    get inventario_compra_etiquetas_path(compra)
    assert_select ".etiqueta__proveedor", count: 2, text: "Prov. DLN"
    assert_select ".etiqueta__medida", count: 2, text: "205/55R16"
    assert_select "#proveedor-compra strong", "DLN"
    assert_select "select[name=proveedor_id]", 0 # en la compra el proveedor es el de la compra
  end

  test "de un producto: proveedor opcional de la empresa; un id de otra empresa o inactivo se ignora" do
    propio = proveedor!(:principal, "PR01")
    inactivo = proveedor!(:principal, "VIEJO", activo: false)
    ajeno = proveedor!(:secundaria, "AJENO")
    iniciar_sesion(usuarios(:bodeguero))

    get inventario_producto_etiquetas_path(productos(:arroz))
    assert_select "select#proveedor-etiqueta option", 2 # «Sin proveedor» y el activo
    assert_select "select#proveedor-etiqueta option", text: "PR01 · Proveedor PR01"
    assert_select ".etiqueta__extra", 0

    get inventario_producto_etiquetas_path(productos(:arroz), proveedor_id: propio.id)
    assert_select ".etiqueta__proveedor", "Prov. PR01"
    assert_select "select#proveedor-etiqueta option[selected][value=?]", propio.id.to_s

    [ ajeno.id, inactivo.id, "x", "" ].each do |id|
      get inventario_producto_etiquetas_path(productos(:arroz), proveedor_id: id)
      assert_response :success
      assert_select ".etiqueta__proveedor", 0
    end
    get inventario_producto_etiquetas_path(productos(:arroz), proveedor_id: { id: propio.id })
    assert_select ".etiqueta__proveedor", 0
    assert_respuesta_aislada("AJENO", "Proveedor AJENO")
  end

  test "costo en clave: apagado por defecto, solo con clave en la empresa, y nunca dentro del QR" do
    llanta!
    iniciar_sesion(usuarios(:bodeguero))
    get inventario_producto_etiquetas_path(productos(:arroz), costo: "1")
    assert_select "#con-costo", 0 # la empresa no tiene clave: no se ofrece
    assert_select ".etiqueta__clave", 0

    empresas(:principal).update!(clave_costo: "MURCIELAGO")
    get inventario_producto_etiquetas_path(productos(:arroz))
    assert_select "#con-costo:not([checked])"
    assert_select ".etiqueta__clave", 0

    get inventario_producto_etiquetas_path(productos(:arroz), costo: "1", cantidad: 2)
    assert_select "#con-costo[checked]"
    assert_select ".etiqueta__clave", count: 2, text: "MLIO" # L 1,750 => 1 7 5 0
    # El QR es exactamente el del código: el costo cifrado no entra al símbolo.
    qr = Etiquetas::Qr.new(productos(:arroz).codigo).svg
    assert_equal 2, response.body.scan(qr).size
    css_select(".etiqueta__simbolo").each { |simbolo| refute_includes simbolo.to_html, "MLIO" }

    # Code 128: lo mismo.
    empresas(:principal).update!(formato_etiqueta: "code128")
    get inventario_producto_etiquetas_path(productos(:arroz), costo: "1")
    assert_includes response.body, Etiquetas::Code128.new(productos(:arroz).codigo).svg
    assert_select ".etiqueta__clave", "MLIO"
  end

  test "costo en clave en una compra, con el costo promedio del producto" do
    empresas(:principal).update!(clave_costo: "MURCIELAGO")
    iniciar_sesion(usuarios(:bodeguero))
    post inventario_compras_path, params: parametros_compra(bodega: bodegas(:centro), referencia: "F-ETQ-CLAVE",
                                                            lineas: [ [ productos(:cerveza), "1", "22" ] ])
    compra = con_tenant(empresas(:principal)) { Compra.find_by!(referencia: "F-ETQ-CLAVE") }
    get inventario_compra_etiquetas_path(compra)
    assert_select ".etiqueta__clave", 0
    get inventario_compra_etiquetas_path(compra, costo: "1")
    costo = con_tenant(empresas(:principal)) { productos(:cerveza).reload.costo_centavos }
    assert_select ".etiqueta__clave", empresas(:principal).costo_en_clave(costo)
  end

  test "tamaño por impresión: 50x25, 100x50 y 4x6; uno desconocido usa el de la empresa" do
    iniciar_sesion(usuarios(:admin))
    { "50x25" => "size: 50mm 25mm", "100x50" => "size: 100mm 50mm", "100x150" => "size: 101.6mm 152.4mm" }.each do |tamano, pagina|
      get inventario_producto_etiquetas_path(productos(:arroz), tamano: tamano)
      assert_response :success
      assert_includes response.body, pagina, tamano
      assert_select ".etiqueta.etiqueta--#{tamano}", 1
      assert_select "select#tamano-etiqueta option[selected][value=?]", tamano
    end
    assert_select "select#tamano-etiqueta option", 3

    empresas(:principal).update!(tamano_etiqueta: "100x50")
    [ "A4", "", "100x150; color: red" ].each do |tamano|
      get inventario_producto_etiquetas_path(productos(:arroz), tamano: tamano)
      assert_includes response.body, "size: 100mm 50mm"
      assert_select ".etiqueta.etiqueta--100x50", 1
    end
    get inventario_producto_etiquetas_path(productos(:arroz), tamano: [ "100x150" ])
    assert_select ".etiqueta.etiqueta--100x50", 1

    # Una compra también escoge el tamaño.
    compra = con_tenant(empresas(:principal)) { Compra.create!(bodega: bodegas(:centro), proveedor: "Llantas del Norte") }
    get inventario_compra_etiquetas_path(compra, tamano: "100x150")
    assert_includes response.body, "size: 101.6mm 152.4mm"
    assert_select "select#tamano-etiqueta option[selected][value=?]", "100x150"
  end

  test "4x6: nombre, medida, condición, proveedor, clave y empresa en una sola etiqueta" do
    llanta!(condicion: "nueva")
    empresas(:principal).update!(clave_costo: "MURCIELAGO")
    proveedor = proveedor!(:principal, "PR01")
    iniciar_sesion(usuarios(:admin))
    get inventario_producto_etiquetas_path(productos(:arroz), tamano: "100x150", proveedor_id: proveedor.id, costo: "1")
    assert_select ".etiqueta--100x150" do
      assert_select ".etiqueta__simbolo svg path"
      assert_select ".etiqueta__empresa", empresas(:principal).nombre_visible
      assert_select ".etiqueta__medida", "205/55R16"
      assert_select ".etiqueta__nombre", productos(:arroz).nombre
      assert_select ".etiqueta__condicion--nueva", "NUEVA"
      assert_select ".etiqueta__proveedor", "Prov. PR01"
      assert_select ".etiqueta__clave", "MLIO"
    end
  end
end
