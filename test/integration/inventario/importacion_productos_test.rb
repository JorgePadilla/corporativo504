require "test_helper"

# Importar productos desde un CSV (solo admin): vista previa sin escribir, confirmación todo o nada con la existencia
# inicial en el kardex (CARGA-INICIAL), doble envío sin duplicar stock y aislamiento entre empresas.
class Inventario::ImportacionProductosTest < ActionDispatch::IntegrationTest
  include InventarioPruebasHelper

  ENCABEZADO = "codigo;nombre;medida;condicion;categoria;unidad;precio;costo;isv;minimo;existencia;bodega".freeze

  def csv(*filas, encabezado: ENCABEZADO, bom: false)
    texto = "#{"﻿" if bom}#{encabezado}\n#{filas.join("\n")}\n"
    Rack::Test::UploadedFile.new(StringIO.new(texto.b), "text/csv", original_filename: "productos.csv")
  end

  def vista_previa(archivo, bodega_id: nil)
    post inventario_importar_productos_path, params: { archivo: archivo, bodega_id: bodega_id }
  end

  def datos_firmados = css_select("#form-confirmar input[name=datos]").first&.[]("value")
  # Productos, kardex y existencias de todas las empresas (para assert_no_difference).
  def contar = [ Producto, MovimientoInventario, Existencia ].map { |modelo| -> { sin_tenant { modelo.count } } }

  test "el admin ve el botón, el formulario y descarga la plantilla" do
    iniciar_sesion(usuarios(:admin))
    get inventario_productos_path
    assert_select "a[href='#{inventario_importar_productos_path}']", text: "Importar CSV"

    get inventario_importar_productos_path
    assert_response :success
    assert_select "#form-importacion input[type=file][name=archivo]"
    assert_select "#form-importacion select[name=bodega_id] option", text: "Bodega Centro · Tienda Centro"

    get inventario_plantilla_importar_productos_path
    assert_response :success
    assert_equal "text/csv", response.media_type
    assert_match(/attachment; filename="plantilla-productos.csv"/, response.headers["Content-Disposition"])
    cuerpo = response.body.dup.force_encoding(Encoding::UTF_8)
    assert cuerpo.start_with?("﻿codigo,nombre,medida,condicion,categoria,unidad,precio,costo,isv,minimo,existencia,bodega")
    assert_includes cuerpo, "Llanta 205/55R16"
  end

  test "la plantilla, tal como se descarga, pasa la vista previa sin errores" do
    iniciar_sesion(usuarios(:admin))
    get inventario_plantilla_importar_productos_path
    vista_previa(Rack::Test::UploadedFile.new(StringIO.new(response.body), "text/csv", original_filename: "plantilla.csv"),
                 bodega_id: bodegas(:centro).id)
    assert_response :success
    assert_select "#errores", count: 0
    assert_select "#filas-importacion tbody tr", 2
    assert datos_firmados.present?
  end

  test "la vista previa muestra nuevo / actualizar / errores y no escribe nada" do
    iniciar_sesion(usuarios(:admin))
    assert_no_difference contar do
      vista_previa(csv("LL1;Llanta 205/55R16;205/55R16;nueva;Llantas;;1,750.50;1200;15;4;8;Bodega Centro",
                       "#{productos(:arroz).codigo};Arroz 1 lb;;;;;22.00;;;;;",
                       "LL3;Precio malo;;;;;12,5;;15;;;",
                       "LL1;Repetida;;;;;10;;15;;;", bom: true))
    end
    assert_response :success
    assert_select "#errores", text: /2 filas tienen errores: no se importa nada/
    assert_select "#form-confirmar", count: 0
    assert_select "#form-importacion" # para subir el archivo corregido
    assert_select "#filas-importacion tbody tr", 4
    assert_select "#filas-importacion tbody tr:nth-child(1)", text: /Nuevo.*LL1.*Llanta 205\/55R16.*205\/55R16/m
    assert_select "#filas-importacion tbody tr:nth-child(1)", text: /8 UND.*Bodega Centro · L 1,200.00 c\/u/m
    assert_select "#filas-importacion tbody tr:nth-child(2)", text: /Actualizar.*Arroz 1 lb/m
    assert_select "#filas-importacion tbody tr:nth-child(3)", text: /Error.*El precio "12,5" no es un monto válido/m
    assert_select "#filas-importacion tbody tr:nth-child(4)", text: /repetido en el archivo \(fila 2\)/
    assert_equal "Arroz Progreso 1 lb", productos(:arroz).reload.nombre
  end

  test "errores del archivo: sin archivo, sin columnas obligatorias" do
    iniciar_sesion(usuarios(:admin))
    post inventario_importar_productos_path, params: { bodega_id: bodegas(:centro).id }
    assert_response :success
    assert_select "#errores", text: /Escoja el archivo CSV/

    vista_previa(csv("A;B", encabezado: "codigo;nombre"))
    assert_select "#errores", text: /Faltan columnas.*precio/
    assert_select "#form-confirmar", count: 0
  end

  test "confirmar crea los productos, la existencia como compra CARGA-INICIAL y muestra el resultado" do
    iniciar_sesion(usuarios(:admin))
    vista_previa(csv("LL1;Llanta 205/55R16;205/55r16;nueva;Llantas;;1,750.50;1,200.00;15;4;8;",
                     "LL2;Llanta 195/65R15;195/65R15;usada;Llantas usadas;;650;400;exento;;2;Bodega Norte",
                     "LL3;Válvula;;;Accesorios;;25;;15;;;"),
                 bodega_id: bodegas(:centro).id)
    assert_select "#form-confirmar", text: /Se crean 3 y se actualizan 0.*2 productos nuevos entran con existencia/m

    assert_difference -> { sin_tenant { Producto.count } } => 3, -> { sin_tenant { MovimientoInventario.count } } => 2 do
      post inventario_confirmar_importar_productos_path, params: { datos: datos_firmados }
    end
    assert_redirected_to inventario_resultado_importar_productos_path
    assert_equal 303, response.status
    follow_redirect!
    assert_select "#resultado-importacion", text: /Productos creados\s*3/
    assert_select "#resultado-importacion", text: /Con existencia inicial\s*2/
    assert_select "#flash", count: 0 # los conteos viajan en el flash pero no se pintan como mensaje

    llanta, usada, valvula = sin_tenant { Producto.where(empresa: empresas(:principal), codigo: %w[LL1 LL2 LL3]).order(:codigo).to_a }
    assert_equal [ 175_050, 120_000, "205/55R16", "nueva", "g15", 4_000 ],
                 [ llanta.precio_centavos, llanta.costo_centavos, llanta.medida, llanta.condicion, llanta.tipo_isv, llanta.stock_minimo_milesimas ]
    assert_equal [ 40_000, "usada", "exento" ], [ usada.costo_centavos, usada.condicion, usada.tipo_isv ]
    assert_equal 0, valvula.costo_centavos
    assert_equal 8_000, existencia(bodegas(:centro), llanta)
    assert_equal 2_000, existencia(bodegas(:norte), usada)

    movimientos = sin_tenant { MovimientoInventario.where(producto: [ llanta, usada ]).order(:id).to_a }
    assert_equal [ %w[compra CARGA-INICIAL], %w[compra CARGA-INICIAL] ], movimientos.map { |m| [ m.tipo, m.referencia ] }
    assert_equal [ usuarios(:admin).id ], movimientos.map(&:usuario_id).uniq

    # El kardex del producto muestra la carga inicial
    get inventario_producto_kardex_path(llanta)
    assert_select "body", text: /CARGA-INICIAL/
  end

  test "un producto que ya existe se actualiza sin tocar existencia ni costo" do
    arroz = productos(:arroz)
    kardex!(bodegas(:centro), arroz, :compra, 10_000, costo_unit_centavos: 1_700)
    iniciar_sesion(usuarios(:admin))
    vista_previa(csv("#{arroz.codigo};Arroz Progreso 2 lb;2 LB;;Abarrotes;;43.00;99.00;exento;20;50;Bodega Centro"))
    assert_select "#filas-importacion tbody tr", text: /Actualizar.*La existencia no se carga.*El costo no se cambia/m

    assert_no_difference -> { sin_tenant { MovimientoInventario.count } } do
      post inventario_confirmar_importar_productos_path, params: { datos: datos_firmados }
    end
    follow_redirect!
    assert_select "#resultado-importacion", text: /Productos actualizados\s*1/
    arroz.reload
    assert_equal [ "Arroz Progreso 2 lb", "2 LB", "Abarrotes", 4_300, "exento", 20_000, 1_700, "UND" ],
                 [ arroz.nombre, arroz.medida, arroz.categoria, arroz.precio_centavos, arroz.tipo_isv, arroz.stock_minimo_milesimas,
                   arroz.costo_centavos, arroz.unidad ]
    assert_equal 10_000, existencia(bodegas(:centro), arroz)
  end

  test "una fila con error en la confirmación bloquea toda la importación" do
    iniciar_sesion(usuarios(:admin))
    vista_previa(csv("LL1;Llanta;;;;;100;60;15;;5;Bodega Norte", "LL2;Otra;;;;;100;60;15;;5;Bodega Centro"))
    datos = datos_firmados
    assert datos.present?

    # Entre la vista previa y la confirmación se desactiva la Bodega Norte: la fila 2 ya no vale y no entra nada.
    sin_tenant { bodegas(:norte).update!(activa: false) }
    assert_no_difference contar do
      post inventario_confirmar_importar_productos_path, params: { datos: datos }
    end
    assert_response :unprocessable_entity
    assert_select "#errores", text: /1 fila tiene errores/
    assert_select "#filas-importacion tbody tr:nth-child(1)", text: /La bodega "Bodega Norte" no existe, está inactiva/
  end

  test "doble envío de la confirmación no duplica la existencia" do
    iniciar_sesion(usuarios(:admin))
    vista_previa(csv("LL1;Llanta;;;;;100;60;15;;5;Bodega Centro"))
    datos = datos_firmados

    post inventario_confirmar_importar_productos_path, params: { datos: datos }
    assert_no_difference contar do
      post inventario_confirmar_importar_productos_path, params: { datos: datos }
    end
    follow_redirect!
    assert_select "header", text: /No hubo cambios/
    assert_select "#resultado-importacion", text: /Sin cambios\s*1/
    llanta = sin_tenant { Producto.find_by!(empresa: empresas(:principal), codigo: "LL1") }
    assert_equal 5_000, existencia(bodegas(:centro), llanta)
    assert_equal 1, sin_tenant { MovimientoInventario.where(producto: llanta).count }
  end

  test "datos firmados alterados, vacíos o de otro usuario no se aceptan" do
    iniciar_sesion(usuarios(:admin))
    vista_previa(csv("LL1;Llanta;;;;;100;;15;;;"))
    datos = datos_firmados

    [ "#{datos}x", "", "texto" ].each do |malo|
      post inventario_confirmar_importar_productos_path, params: { datos: malo }
      assert_redirected_to inventario_importar_productos_path
    end
    post inventario_confirmar_importar_productos_path, params: { datos: [ datos ] }
    assert_redirected_to inventario_importar_productos_path

    cerrar_sesion
    iniciar_sesion(usuarios(:dueno), empresa: empresas(:principal)) # otro admin de la misma empresa
    assert_no_difference contar do
      post inventario_confirmar_importar_productos_path, params: { datos: datos }
    end
    assert_redirected_to inventario_importar_productos_path
    follow_redirect!
    assert_select "body", text: /La vista previa venció o no es válida/
  end

  test "solo el admin importa: supervisor, cajero y bodeguero reciben 403 en cada acción" do
    %i[supervisor cajero bodeguero].each do |rol|
      iniciar_sesion(usuarios(rol))
      get inventario_productos_path
      assert_select "a", text: "Importar CSV", count: 0

      get inventario_importar_productos_path
      assert_response :forbidden, rol
      get inventario_plantilla_importar_productos_path
      assert_response :forbidden, rol
      assert_no_difference contar do
        vista_previa(csv("LL1;Llanta;;;;;100;60;15;;5;Bodega Centro"))
        assert_response :forbidden, rol
        post inventario_confirmar_importar_productos_path, params: { datos: "x" }
        assert_response :forbidden, rol
      end
      get inventario_resultado_importar_productos_path
      assert_response :forbidden, rol
      cerrar_sesion
    end
  end

  test "aislamiento: los códigos de otra empresa no existen aquí y sus bodegas se rechazan" do
    clavos = productos(:clavos)
    kardex!(bodegas(:segunda), clavos, :compra, 40_000, costo_unit_centavos: 2_500)
    iniciar_sesion(usuarios(:admin))

    get inventario_importar_productos_path
    assert_respuesta_aislada(bodegas(:segunda).nombre, tiendas(:segunda).nombre)

    get inventario_plantilla_importar_productos_path
    refute_includes response.body.dup.force_encoding(Encoding::UTF_8), bodegas(:segunda).nombre

    # El código de los clavos de B es nuevo para A (no "actualizar" ni sus datos)
    vista_previa(csv("#{clavos.codigo};Clavo propio de A;;;;;10;5;15;;3;"), bodega_id: bodegas(:centro).id)
    assert_select "#filas-importacion tbody tr", text: /Nuevo.*Clavo propio de A/m
    assert_respuesta_aislada(clavos.nombre, tiendas(:segunda).nombre, bodegas(:segunda).nombre, "L 25.00")

    # La bodega de B por nombre: error de la fila
    vista_previa(csv("LLB;Llanta;;;;;10;5;15;;3;#{bodegas(:segunda).nombre}"))
    assert_select "#filas-importacion tbody tr", text: /La bodega "Bodega Guamilito" no existe, está inactiva o no la puede usar/
    assert_respuesta_aislada(clavos.nombre, tiendas(:segunda).nombre)

    # La bodega de B como bodega por omisión (id en el formulario): error del archivo
    vista_previa(csv("LLB;Llanta;;;;;10;5;15;;3;"), bodega_id: bodegas(:segunda).id)
    assert_select "#errores", text: /La bodega escogida en el formulario no existe/
    assert_select "#form-confirmar", count: 0
    assert_respuesta_aislada(clavos.nombre, bodegas(:segunda).nombre, tiendas(:segunda).nombre)

    # Confirmar el código de B en A crea un producto de A y no toca el de B
    vista_previa(csv("#{clavos.codigo};Clavo propio de A;;;;;10;5;15;;3;"), bodega_id: bodegas(:centro).id)
    post inventario_confirmar_importar_productos_path, params: { datos: datos_firmados }
    assert_equal "Clavo de 2 pulgadas (libra)", clavos.reload.nombre
    assert_equal 40_000, existencia(bodegas(:segunda), clavos)
    propio = sin_tenant { Producto.find_by!(empresa: empresas(:principal), codigo: clavos.codigo) }
    assert_equal 3_000, existencia(bodegas(:centro), propio)
  end

  test "aislamiento: lo firmado en una empresa no sirve en otra" do
    sin_tenant { Membresia.create!(usuario: usuarios(:admin), empresa: empresas(:secundaria), rol: "admin") }
    iniciar_sesion(usuarios(:admin), empresa: empresas(:principal))
    vista_previa(csv("LLX;Llanta;;;;;100;;15;;;"))
    datos = datos_firmados
    assert datos.present?

    patch seleccion_empresa_path, params: { empresa_id: empresas(:secundaria).id }
    assert_no_difference contar do
      post inventario_confirmar_importar_productos_path, params: { datos: datos }
    end
    assert_redirected_to inventario_importar_productos_path
    assert_nil sin_tenant { Producto.find_by(codigo: "LLX") }
  end
end
