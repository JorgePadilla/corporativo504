require "test_helper"

# Importación de productos: validación de cada fila, nuevo / actualizar, existencia inicial y guardado todo o nada.
class Inventario::ImportacionTest < ActiveSupport::TestCase
  include InventarioPruebasHelper

  ENCABEZADO = "codigo;nombre;medida;condicion;categoria;unidad;precio;costo;isv;minimo;existencia;bodega".freeze

  def importacion(filas, bodega_id: nil, empresa: empresas(:principal))
    texto = "#{ENCABEZADO}\n#{Array(filas).join("\n")}\n"
    con_tenant(empresa) do
      Inventario::Importacion.new(texto: texto, bodegas: Bodega.where(empresa: empresa).activas, usuario: usuarios(:admin),
                                  bodega_id: bodega_id).analizar
    end
  end

  def guardar(importacion, empresa: empresas(:principal)) = con_tenant(empresa) { importacion.guardar }
  def fila(importacion, numero = 2) = importacion.filas.find { |f| f.numero == numero }

  test "producto nuevo: montos con o sin coma de miles, impuesto 15/18/exento/g15/g18, unidad UND por omisión" do
    imp = importacion([
      "LL1;Llanta uno;205/55r16;Nueva;Llantas;;1,750.50;1200;15;4;;",
      "LL2;Llanta dos;;usada;;LB;1750.5;;18 %;2.5;;",
      "LL3;Llanta tres;;;;;L 10;;Exento;;;",
      "LL4;Llanta cuatro;;;;;10;;g15;;;",
      "LL5;Llanta cinco;;;;;10;;G18;;;"
    ])
    assert imp.valida?, imp.filas.flat_map(&:errores).inspect
    productos = imp.filas.map(&:producto)
    assert_equal %w[g15 g18 exento g15 g18], productos.map(&:tipo_isv)
    assert_equal [ 175_050, 175_050, 1_000, 1_000, 1_000 ], productos.map(&:precio_centavos)
    assert_equal %w[UND LB UND UND UND], productos.map(&:unidad)
    assert_equal [ "205/55R16", nil ], productos.first(2).map(&:medida)
    assert_equal [ "nueva", "usada", nil ], productos.first(3).map(&:condicion)
    assert_equal [ 4_000, 2_500, 0 ], productos.first(3).map(&:stock_minimo_milesimas)
    assert_equal [ :nuevo ], imp.filas.map(&:estado).uniq
    assert_includes fila(imp).avisos.join, "El costo no se guarda sin existencia"
  end

  test "errores por fila: obligatorios, números, opciones y la coma decimal" do
    imp = importacion([
      ";Sin código;;;;;10;;15;;;",
      "A1;;;;;;10;;15;;;",
      "A2;Sin precio;;;;;;;15;;;",
      "A3;Sin impuesto;;;;;10;;;;;",
      "A4;Coma decimal;;;;;12,5;;15;;;",
      "A5;Opciones malas;;seminueva;;KG;10;;12;;;",
      "A6;Cantidades malas;;;;;10;;15;-1;1.2345;",
      "A7;Demasiado caro;;;;;99,999,999.00;;15;;;"
    ])
    refute imp.valida?
    errores = imp.filas.to_h { |f| [ f.numero, f.errores.join(" | ") ] }
    assert_match(/Falta el código/, errores[2])
    assert_match(/Falta el nombre/, errores[3])
    assert_match(/Falta el precio/, errores[4])
    assert_match(/Falta el impuesto/, errores[5])
    assert_match(/El precio "12,5" no es un monto válido/, errores[6])
    assert_match(/La condición "seminueva" no se conoce/, errores[7])
    assert_match(/La unidad "KG" no se conoce/, errores[7])
    assert_match(/El impuesto "12" no se conoce/, errores[7])
    assert_match(/El mínimo no puede ser negativo/, errores[8])
    assert_match(/La existencia "1.2345" no es una cantidad válida/, errores[8])
    assert_match(/El precio es demasiado grande/, errores[9])
    assert imp.filas.all?(&:error?)
  end

  test "código repetido dentro del archivo" do
    imp = importacion([ "A1;Uno;;;;;10;;15;;;", "A2;Dos;;;;;10;;15;;;", "A1;Otra vez;;;;;10;;15;;;" ])
    assert_equal [ :nuevo, :nuevo, :error ], imp.filas.map(&:estado)
    assert_match(/repetido en el archivo \(fila 2\)/, fila(imp, 4).errores.join)

    otras_mayusculas = importacion([ "LL1;Uno;;;;;10;;15;;;", "ll1;Dos;;;;;10;;15;;;" ])
    assert_equal [ :nuevo, :error ], otras_mayusculas.filas.map(&:estado)
  end

  test "un código que ya existe se actualiza; las celdas vacías dejan lo que tenía; costo, existencia y unidad no se tocan" do
    cerveza = productos(:cerveza) # g18, UND, sin categoría nueva
    imp = importacion("#{cerveza.codigo};Cerveza lata 355 ml;;;;LB;35.00;99.00;;;5;Bodega Centro")
    f = fila(imp)
    assert_equal :actualizar, f.estado
    assert_equal [ "Cerveza lata 355 ml", 3_500, "g18", "Bebidas", "UND", 2_200 ],
                 [ f.producto.nombre, f.producto.precio_centavos, f.producto.tipo_isv, f.producto.categoria, f.producto.unidad,
                   f.producto.costo_centavos ]
    assert_match(/unidad no se cambia/, f.avisos.join)
    assert_match(/existencia no se carga/, f.avisos.join)
    assert_match(/costo no se cambia/, f.avisos.join)
    refute f.carga_existencia?

    sin_cambios = importacion("#{cerveza.codigo};#{cerveza.nombre};;;;;30;;18;;;")
    assert_equal :sin_cambios, fila(sin_cambios).estado
  end

  test "el mismo código con otras mayúsculas es un error (el escáner no sabría cuál es)" do
    imp = importacion("frijol-lb;Frijol;;;;;10;;exento;;;")
    assert_match(/Ya existe el código FRIJOL-LB/, fila(imp).errores.join)
  end

  test "existencia inicial: exige costo mayor que 0 y una bodega (de la fila o la escogida)" do
    imp = importacion([ "N1;Sin costo;;;;;10;;15;;3;Bodega Centro", "N2;Sin bodega;;;;;10;5;15;;3;",
                        "N3;Con bodega;;;;;10;5;15;;3;bodega norte", "N4;Bodega rara;;;;;10;5;15;;3;Bodega Sur" ])
    assert_match(/escriba el costo \(mayor que 0\)/, fila(imp, 2).errores.join)
    assert_match(/escriba la bodega o escoja una bodega/, fila(imp, 3).errores.join)
    assert_equal bodegas(:norte), fila(imp, 4).bodega
    assert_match(/La bodega "Bodega Sur" no existe/, fila(imp, 5).errores.join)

    con_omision = importacion("N2;Sin bodega;;;;;10;5;15;;3;", bodega_id: bodegas(:centro).id.to_s)
    assert con_omision.valida?
    assert_equal bodegas(:centro), fila(con_omision).bodega
  end

  test "dos bodegas con el mismo nombre: hay que escribir también la tienda" do
    sin_tenant { Bodega.create!(empresa: empresas(:principal), tienda: tiendas(:norte), nombre: "Bodega Centro") }
    imp = importacion([ "N1;Uno;;;;;10;5;15;;3;Bodega Centro", "N2;Dos;;;;;10;5;15;;3;Bodega Centro · Tienda Norte" ])
    assert_match(/varias bodegas llamadas/, fila(imp, 2).errores.join)
    assert_equal "Tienda Norte", fila(imp, 3).bodega.tienda.nombre
  end

  test "guardar: crea, actualiza y registra la existencia como compra CARGA-INICIAL al costo de la fila" do
    imp = importacion([ "N1;Llanta nueva;;;Llantas;;1,750.50;1,200.00;15;;8;Bodega Centro",
                        "#{productos(:arroz).codigo};Arroz 1 lb;;;;;22;;;;;" ])
    assert guardar(imp)
    assert_equal({ "nuevos" => 1, "actualizados" => 1, "sin_cambios" => 0, "con_existencia" => 1 }, imp.resultado)

    llanta = sin_tenant { Producto.find_by!(empresa: empresas(:principal), codigo: "N1") }
    assert_equal [ 120_000, 175_050 ], [ llanta.costo_centavos, llanta.precio_centavos ]
    movimiento = sin_tenant { MovimientoInventario.find_by!(producto: llanta) }
    assert_equal [ "compra", 8_000, 120_000, "CARGA-INICIAL", bodegas(:centro).id, usuarios(:admin).id ],
                 [ movimiento.tipo, movimiento.cantidad_milesimas, movimiento.costo_unit_centavos, movimiento.referencia,
                   movimiento.bodega_id, movimiento.usuario_id ]
    assert_equal 8_000, existencia(bodegas(:centro), llanta)
    assert_equal [ "Arroz 1 lb", 2_200, 1_700 ], productos(:arroz).reload.then { |p| [ p.nombre, p.precio_centavos, p.costo_centavos ] }
  end

  test "guardar dos veces el mismo archivo no duplica el stock" do
    filas = "N1;Llanta nueva;;;;;100;60;15;;8;Bodega Centro"
    assert guardar(importacion(filas))
    segunda = importacion(filas)
    assert guardar(segunda)
    assert_equal({ "nuevos" => 0, "actualizados" => 0, "sin_cambios" => 1, "con_existencia" => 0 }, segunda.resultado)
    llanta = sin_tenant { Producto.find_by!(codigo: "N1") }
    assert_equal 8_000, existencia(bodegas(:centro), llanta)
    assert_equal 1, sin_tenant { MovimientoInventario.where(producto: llanta).count }
  end

  test "una fila con error no guarda nada" do
    imp = importacion([ "N1;Buena;;;;;10;5;15;;3;Bodega Centro", "N2;Mala;;;;;10,5;;15;;;" ])
    assert_no_difference [ -> { sin_tenant { Producto.count } }, -> { sin_tenant { MovimientoInventario.count } } ] do
      refute guardar(imp)
    end
    assert_nil imp.resultado
  end

  test "si la bodega se desactivó entre la vista previa y la confirmación, se deshace todo" do
    imp = importacion([ "N1;Uno;;;;;10;5;15;;3;Bodega Norte" ])
    assert imp.valida?
    sin_tenant { bodegas(:norte).update!(activa: false) }
    assert_no_difference -> { sin_tenant { Producto.count } } do
      refute guardar(imp)
    end
    assert_match(/Bodega Norte/, imp.filas.first.errores.join)
  end

  test "aislamiento: un código de otra empresa es nuevo aquí, y sus bodegas no existen" do
    clavos = productos(:clavos)
    imp = importacion([ "#{clavos.codigo};Clavo propio;;;;;10;5;15;;3;Bodega Guamilito", "#{clavos.codigo}X;Otro;;;;;10;;15;;;" ])
    assert_nil fila(imp).producto.id
    assert_match(/La bodega "Bodega Guamilito" no existe/, fila(imp).errores.join)

    ajena = importacion("#{clavos.codigo};Clavo;;;;;10;5;15;;3;", bodega_id: bodegas(:segunda).id.to_s)
    assert_match(/La bodega escogida en el formulario no existe/, ajena.errores.join)
    refute ajena.valida?
  end
end
