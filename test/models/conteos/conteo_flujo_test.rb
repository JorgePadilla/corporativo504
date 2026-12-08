require "test_helper"

# Conteo físico (llantera, cliente 2): lecturas que suman en SQL, cierre con ceros y foto del sistema, aplicación como
# ajustes de kardex con la referencia CONTEO-<id>, idempotencia y un solo conteo abierto por bodega.
class ConteoFlujoTest < ActiveSupport::TestCase
  include InventarioPruebasHelper
  include ConteosPruebasHelper

  setup do
    @empresa = empresas(:principal)
    @centro = bodegas(:centro)
    @arroz = productos(:arroz)
    @cerveza = productos(:cerveza)
    @frijol = productos(:frijol)
    kardex!(@centro, @arroz, :compra, 10_000, costo_unit_centavos: 1_700)  # 10 en el sistema
    kardex!(@centro, @cerveza, :compra, 5_000, costo_unit_centavos: 2_200) # 5 en el sistema
    kardex!(@centro, @frijol, :compra, 3_500, costo_unit_centavos: 2_000)  # 3.5 lb en el sistema
    kardex!(bodegas(:norte), @cerveza, :compra, 7_000, costo_unit_centavos: 2_200) # otra bodega: no entra
    @conteo = abrir_conteo!(@centro, usuarios(:bodeguero))
  end

  test "cada lectura suma 1 unidad; con cantidad suma lo escrito; código en minúsculas también sirve" do
    contar!(@conteo, "7421000000017", veces: 3)
    contar!(@conteo, "frijol-lb", cantidad: "2.25")
    contar!(@conteo, "FRIJOL-LB", cantidad: "1")

    lineas = lineas_de(@conteo)
    assert_equal 3_000, lineas[@arroz.id].contado_milesimas
    assert_equal 3_250, lineas[@frijol.id].contado_milesimas
    assert_nil lineas[@arroz.id].sistema_milesimas
    assert_equal @empresa.id, lineas[@arroz.id].empresa_id
  end

  test "lecturas que se cruzan suman todo: el incremento es en SQL, no con lo que cada una leyó" do
    con_tenant(@empresa) do
      lectura_a = Inventario::Conteo::Lectura.new(@conteo)
      lectura_b = Inventario::Conteo::Lectura.new(ConteoInventario.find(@conteo.id))
      linea_vieja = lectura_a.sumar!(codigo: "7421000000017").linea # la tableta A se queda con contado = 1
      5.times { lectura_b.sumar!(codigo: "7421000000017") }
      resultado = lectura_a.sumar!(codigo: "7421000000017")
      assert_equal 1_000, linea_vieja.contado_milesimas
      assert_equal 7_000, resultado.linea.contado_milesimas
      assert_equal 1, ConteoLinea.where(conteo_inventario: @conteo).count
    end
  end

  test "códigos desconocidos, servicios, inactivos y cantidades malas se rechazan con un mensaje claro" do
    con_tenant(@empresa) do
      Producto.create!(codigo: "SVMONTAJE", nombre: "Montaje y balanceo", precio_centavos: 15_000, servicio: true)
      Producto.create!(codigo: "VIEJO1", nombre: "Llanta descontinuada", precio_centavos: 100, activo: false)
      lectura = Inventario::Conteo::Lectura.new(@conteo)
      { { codigo: "NOEXISTE9" } => "No hay un producto con el código NOEXISTE9.",
        { codigo: "SVMONTAJE" } => "es un servicio",
        { codigo: "VIEJO1" } => "está inactivo",
        { codigo: productos(:clavos).codigo } => "No hay un producto con el código CLAVO-2.", # de otra empresa
        { producto_id: productos(:clavos).id.to_s } => "no existe",
        { codigo: "7421000000017", cantidad: "-1" } => "negativa",
        { codigo: "7421000000017", cantidad: "0" } => "mayor que 0",
        { codigo: "7421000000017", cantidad: "1,5" } => "no es válida",
        { codigo: "7421000000017", cantidad: "7421000000017" } => "demasiado grande",
        {} => "Escanee un código" }.each do |parametros, mensaje|
        error = assert_raises(Inventario::Conteo::Error, parametros.inspect) { lectura.sumar!(**parametros) }
        assert_includes error.message, mensaje
      end
      assert_equal 0, ConteoLinea.where(conteo_inventario: @conteo).count
    end
  end

  test "corregir fija la cantidad (0 se permite) y no acepta una línea de otro conteo" do
    contar!(@conteo, "7421000000017", veces: 4)
    linea = lineas_de(@conteo)[@arroz.id]
    con_tenant(@empresa) do
      lectura = Inventario::Conteo::Lectura.new(@conteo)
      assert_equal 2_500, lectura.fijar!(linea_id: linea.id, cantidad: "2.5").contado_milesimas
      assert_equal 0, lectura.fijar!(linea_id: linea.id, cantidad: "0").contado_milesimas
      assert_raises(Inventario::Conteo::Error) { lectura.fijar!(linea_id: linea.id, cantidad: "") }
      otro = ConteoInventario.create!(bodega: bodegas(:norte), iniciado_por: usuarios(:admin))
      assert_raises(ActiveRecord::RecordNotFound) { Inventario::Conteo::Lectura.new(otro).fijar!(linea_id: linea.id, cantidad: "9") }
    end
  end

  test "cerrar: lo no contado con existencia queda en 0 y cada línea guarda la existencia del sistema" do
    contar!(@conteo, "7421000000017", veces: 12) # arroz: 12 contados, 10 en el sistema
    con_tenant(@empresa) do
      sin_existencia = Producto.create!(codigo: "NUEVO1", nombre: "Producto sin movimientos", precio_centavos: 100)
      Inventario::Conteo::Lectura.new(@conteo).sumar!(codigo: "NUEVO1") # contado sin fila de existencia
      Producto.create!(codigo: "SVX", nombre: "Servicio", precio_centavos: 100, servicio: true)
    end

    assert_equal :hecho, cerrar_conteo!(@conteo)
    assert @conteo.estado_cerrado?
    assert_not_nil @conteo.cerrado_at

    lineas = lineas_de(@conteo)
    nuevo = sin_tenant { Producto.find_by!(codigo: "NUEVO1") }
    assert_equal [ @arroz.id, @cerveza.id, @frijol.id, nuevo.id ].sort, lineas.keys.sort # norte y servicios no entran
    assert_equal [ 12_000, 10_000, 2_000 ], [ lineas[@arroz.id].contado_milesimas, lineas[@arroz.id].sistema_milesimas,
                                             lineas[@arroz.id].diferencia_milesimas ]
    assert_equal [ 0, 5_000 ], lineas[@cerveza.id].values_at(:contado_milesimas, :sistema_milesimas)
    assert_equal [ 0, 3_500 ], lineas[@frijol.id].values_at(:contado_milesimas, :sistema_milesimas)
    assert_equal [ 1_000, 0 ], lineas[nuevo.id].values_at(:contado_milesimas, :sistema_milesimas)

    # Cerrar otra vez no cambia nada; ya no acepta lecturas
    assert_equal :sin_cambio, cerrar_conteo!(@conteo)
    error = assert_raises(Inventario::Conteo::Error) { contar!(@conteo, "7421000000017") }
    assert_includes error.message, "ya no está abierto"
    assert_equal 12_000, lineas_de(@conteo)[@arroz.id].contado_milesimas
  end

  test "aplicar: un ajuste por diferencia con referencia CONTEO-<id> y el signo de contado − sistema" do
    contar!(@conteo, "7421000000017", veces: 12) # +2
    contar!(@conteo, "7421000000024", veces: 5)  # 0: sin ajuste
    contar!(@conteo, "FRIJOL-LB", cantidad: "3") # −0.5 lb
    cerrar_conteo!(@conteo)

    assert_difference -> { sin_tenant { MovimientoInventario.tipo_ajuste.count } }, 2 do
      assert_equal :hecho, con_tenant(@empresa) { Inventario::Conteo::Flujo.aplicar!(@conteo, usuarios(:admin)) }
    end
    ajustes = sin_tenant { MovimientoInventario.tipo_ajuste.where(referencia: @conteo.referencia).index_by(&:producto_id) }
    assert_equal "CONTEO-#{@conteo.id}", @conteo.referencia
    assert_equal({ @arroz.id => 2_000, @frijol.id => -500 }, ajustes.transform_values(&:cantidad_milesimas))
    assert_equal usuarios(:admin).id, ajustes[@arroz.id].usuario_id
    assert_includes ajustes[@arroz.id].nota, @conteo.referencia
    assert_equal [ 12_000, 5_000, 3_000 ], [ existencia(@centro, @arroz), existencia(@centro, @cerveza), existencia(@centro, @frijol) ]
    assert_equal 7_000, existencia(bodegas(:norte), @cerveza)
    assert @conteo.estado_aplicado?
    assert_equal usuarios(:admin), @conteo.aplicado_por
    assert_not_nil @conteo.aplicado_at

    # Doble envío: no duplica
    assert_no_difference -> { sin_tenant { MovimientoInventario.count } } do
      assert_equal :sin_cambio, con_tenant(@empresa) { Inventario::Conteo::Flujo.aplicar!(ConteoInventario.find(@conteo.id), usuarios(:admin)) }
    end
    # Aplicado ya no se cancela
    assert_raises(Inventario::Conteo::Error) { con_tenant(@empresa) { Inventario::Conteo::Flujo.cancelar!(@conteo) } }
  end

  test "aplicar uno abierto o cancelado no se puede; cancelar no toca el inventario" do
    error = assert_raises(Inventario::Conteo::Error) { con_tenant(@empresa) { Inventario::Conteo::Flujo.aplicar!(@conteo, usuarios(:admin)) } }
    assert_includes error.message, "solo se aplica un conteo cerrado"

    contar!(@conteo, "7421000000017")
    cerrar_conteo!(@conteo)
    assert_no_difference -> { sin_tenant { MovimientoInventario.count } } do
      assert_equal :hecho, con_tenant(@empresa) { Inventario::Conteo::Flujo.cancelar!(@conteo) }
      assert_equal :sin_cambio, con_tenant(@empresa) { Inventario::Conteo::Flujo.cancelar!(@conteo) }
      assert_raises(Inventario::Conteo::Error) { con_tenant(@empresa) { Inventario::Conteo::Flujo.aplicar!(@conteo, usuarios(:admin)) } }
    end
    assert @conteo.estado_cancelado?
    assert_equal 10_000, existencia(@centro, @arroz)
  end

  test "aplicar con la bodega inactiva no registra nada y deja el conteo cerrado" do
    contar!(@conteo, "7421000000017", veces: 2)
    cerrar_conteo!(@conteo)
    sin_tenant { @centro.update_columns(activa: false) }
    error = assert_no_difference -> { sin_tenant { MovimientoInventario.count } } do
      assert_raises(Inventario::Conteo::Error) { con_tenant(@empresa) { Inventario::Conteo::Flujo.aplicar!(@conteo, usuarios(:admin)) } }
    end
    assert_includes error.message, "inactiva"
    assert @conteo.reload.estado_cerrado?
    assert_nil @conteo.aplicado_at
  end

  test "un solo conteo abierto por bodega; otra bodega sí puede; cerrado el primero, se abre otro" do
    con_tenant(@empresa) do
      apertura = ->(bodega) { Inventario::Conteo::Apertura.new(bodegas: Bodega.all, usuario: usuarios(:bodeguero), bodega_id: bodega.id) }
      repetido = apertura.(@centro)
      assert_not repetido.guardar
      assert_match(/ya tiene un conteo abierto \(CONTEO-#{@conteo.id}\)/, repetido.errors.full_messages.to_sentence)
      assert_equal @conteo, repetido.abierto

      assert apertura.(bodegas(:norte)).guardar
      Inventario::Conteo::Flujo.cerrar!(@conteo)
      nuevo = apertura.(@centro)
      assert nuevo.guardar
      assert nuevo.conteo.estado_abierto?
      assert_equal usuarios(:bodeguero), nuevo.conteo.iniciado_por

      # Bodega inactiva o fuera de las permitidas
      sin_tenant { bodegas(:norte).update_columns(activa: false) }
      inactiva = Inventario::Conteo::Apertura.new(bodegas: Bodega.all, usuario: usuarios(:admin), bodega_id: bodegas(:norte).id)
      assert_not inactiva.guardar
      ajena = Inventario::Conteo::Apertura.new(bodegas: Bodega.all, usuario: usuarios(:admin), bodega_id: bodegas(:segunda).id)
      assert_not ajena.guardar
      assert_includes ajena.errors[:bodega_id].first, "no existe"
    end
  end

  test "reporte de diferencias: sobrantes, faltantes, valor al costo promedio, filtros y ventas durante el conteo" do
    sin_tenant do
      @arroz.update_columns(medida: "205/55R16")
      @cerveza.update_columns(medida: "195/65R15")
    end
    contar!(@conteo, "7421000000017", veces: 12) # +2 × L 17.00
    contar!(@conteo, "7421000000024", veces: 4)  # −1 × L 22.00
    kardex!(@centro, @frijol, :venta, -500)       # una venta mientras se cuenta
    cerrar_conteo!(@conteo)                      # frijol: 0 contado, 3 en el sistema → −3 × L 20.00

    con_tenant(@empresa) do
      d = Inventario::Conteo::Diferencias.new(@conteo)
      assert_equal [ @arroz.id, @cerveza.id, @frijol.id ], d.filas.map { |f| f.producto.id }
      assert_equal [ 3_400, -2_200, -6_000 ], d.filas.map(&:valor_centavos)
      assert_equal [ 3_400, -8_200, -4_800 ], [ d.valor_sobrante, d.valor_faltante, d.valor_neto ]
      assert_equal [ 1, 2 ], [ d.sobrantes.size, d.faltantes.size ]
      assert_equal 1, d.ventas_durante
      assert_equal %w[195/65R15 205/55R16], d.medidas

      por_medida = Inventario::Conteo::Diferencias.new(@conteo, medida: "205/55R16")
      assert_equal [ @arroz.id ], por_medida.filas.map { |f| f.producto.id }
      assert_nil Inventario::Conteo::Diferencias.new(@conteo, medida: "X' OR 1=1").medida

      assert_equal 3, Inventario::Conteo::Diferencias.new(@conteo, solo_con_diferencia: "1").filas.size
    end
  end

  test "aislamiento: conteos y líneas de otra empresa no se ven" do
    contar!(@conteo, "7421000000017")
    ajeno = abrir_conteo!(bodegas(:segunda), usuarios(:cajero_segunda))
    contar!(ajeno, productos(:clavos).codigo)
    assert_aislado(ConteoInventario, propia: @empresa, ajena: empresas(:secundaria))
    assert_aislado(ConteoLinea, propia: @empresa, ajena: empresas(:secundaria))
  end
end
