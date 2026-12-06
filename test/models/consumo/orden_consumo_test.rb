require "test_helper"

# Frente consumo (clínica): una orden de consumo rebaja varios insumos de una vez, todo o nada, con número correlativo
# por empresa. Formulario: Inventario::Consumo (+ Inventario::ConsumoLinea); registro: OrdenConsumo::Registro.
class ConsumoOrdenConsumoTest < ActiveSupport::TestCase
  include InventarioPruebasHelper

  setup do
    @empresa = empresas(:principal)
    @centro = bodegas(:centro)
    kardex!(@centro, productos(:arroz), :compra, 50_000, costo_unit_centavos: 1_700)
    kardex!(@centro, productos(:cerveza), :compra, 24_000, costo_unit_centavos: 2_200)
    kardex!(@centro, productos(:frijol), :compra, 30_000, costo_unit_centavos: 2_000)
  end

  def consumo(bodega_id: @centro.id, nota: "Limpiezas de la semana", lineas: nil, membresia: membresias(:bodeguero))
    lineas ||= [ { producto_id: productos(:arroz).id, cantidad: "2" },
                 { producto_id: productos(:cerveza).id, cantidad: "3" },
                 { producto_id: productos(:frijol).id, cantidad: "1.5" } ]
    Inventario::Consumo.new(bodegas: BodegaPolicy::Scope.new(membresia, Bodega).resolve, usuario: membresia.usuario,
                            bodega_id: bodega_id.to_s, nota: nota,
                            lineas: lineas.map { |linea| linea.transform_values(&:to_s) })
  end

  def conteos = sin_tenant { [ OrdenConsumo.count, MovimientoInventario.count, Existencia.sum(:cantidad_milesimas) ] }

  test "tres líneas crean una orden con número correlativo, tres consumos negativos y las existencias rebajadas" do
    con_tenant(@empresa) do
      formulario = consumo
      assert formulario.guardar, formulario.errors.full_messages.inspect

      orden = formulario.orden
      assert_equal 1, orden.numero
      assert_equal "OC-000001", orden.referencia
      assert_equal "Limpiezas de la semana", orden.nota
      assert_equal usuarios(:bodeguero), orden.usuario
      movimientos = orden.movimientos.order(:id).to_a
      assert_equal 3, movimientos.size
      assert movimientos.all?(&:tipo_consumo?)
      assert_equal [ -2_000, -3_000, -1_500 ], movimientos.map(&:cantidad_milesimas)
      assert movimientos.all? { |m| m.orden_consumo_id == orden.id && m.referencia == "OC-000001" && m.nota == orden.nota }
      assert_equal [ 1_700, 2_200, 2_000 ], movimientos.map(&:costo_unit_centavos), "al costo promedio"
      # 2 × 17.00 + 3 × 22.00 + 1.5 × 20.00 = 34 + 66 + 30
      assert_equal 13_000, orden.costo_total_centavos

      segunda = consumo(lineas: [ { producto_id: productos(:arroz).id, cantidad: "1" } ])
      assert segunda.guardar
      assert_equal 2, segunda.orden.numero
    end
    assert_equal 47_000, existencia(@centro, productos(:arroz))
    assert_equal 21_000, existencia(@centro, productos(:cerveza))
    assert_equal 28_500, existencia(@centro, productos(:frijol))
    assert_equal existencia(@centro, productos(:arroz)), suma_kardex(@centro, productos(:arroz))
  end

  test "si una línea es inválida no queda nada, y el error queda en su fila" do
    antes = conteos
    con_tenant(@empresa) do
      formulario = consumo(lineas: [ { producto_id: productos(:arroz).id, cantidad: "2" },
                                     { producto_id: productos(:cerveza).id, cantidad: "abc" } ])
      refute formulario.guardar
      assert_empty formulario.lineas.first.errors
      assert formulario.lineas.last.errors[:cantidad].any?
      assert_includes formulario.errors[:base], "Revise las líneas marcadas"
    end
    assert_equal antes, conteos
  end

  test "si el kardex falla a media orden se deshace todo (la orden y las líneas ya registradas)" do
    antes = conteos
    con_tenant(@empresa) do
      cerveza = productos(:cerveza)
      cerveza.update_columns(servicio: true) # cambió después de validar: el kardex es el respaldo
      error = assert_raises(Inventario::Kardex::SinStock) do
        OrdenConsumo.registrar!(bodega: @centro, usuario: usuarios(:bodeguero), nota: "Prueba",
                                lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 },
                                          { producto: cerveza, cantidad_milesimas: 1_000 } ])
      end
      assert_match "es un servicio", error.message
    end
    assert_equal antes, conteos
  end

  test "un servicio se rechaza en su fila" do
    con_tenant(@empresa) do
      limpieza = Producto.create!(codigo: "SRV-LIMP", nombre: "Limpieza dental", unidad: "UND", precio_centavos: 80_000,
                                  tipo_isv: "exento", servicio: true)
      formulario = consumo(lineas: [ { producto_id: limpieza.id, cantidad: "1" } ])
      refute formulario.guardar
      assert_equal [ "es un servicio: no lleva inventario" ], formulario.lineas.first.errors[:producto_id]
    end
    assert_equal 0, sin_tenant { OrdenConsumo.count }
  end

  test "la nota es obligatoria y tiene tope" do
    con_tenant(@empresa) do
      [ "", "   " ].each do |nota|
        formulario = consumo(nota: nota)
        refute formulario.guardar
        assert formulario.errors[:nota].any?, nota.inspect
      end
      refute consumo(nota: "x" * 501).guardar
    end
    assert_equal 0, sin_tenant { OrdenConsumo.count }
  end

  test "cantidades inválidas: vacía, cero, negativa, coma decimal, texto, enorme y fracciones en UND" do
    con_tenant(@empresa) do
      { "" => :blank, "0" => :greater_than, "-2" => :greater_than, "1,5" => :invalid, "abc" => :invalid,
        "1.2345" => :invalid, "1000000" => :invalid, "99999999999999999999999" => :invalid, "1.5" => :invalid }.each do |texto, tipo|
        formulario = consumo(lineas: [ { producto_id: productos(:arroz).id, cantidad: texto } ])
        refute formulario.guardar, texto
        errores = formulario.lineas.first.errors
        assert errores[:cantidad].any?, texto
        assert errores.of_kind?(:cantidad, tipo), "#{texto}: #{errores.details.inspect}" unless tipo == :invalid
      end
      assert_match "número entero", consumo(lineas: [ { producto_id: productos(:arroz).id, cantidad: "1.5" } ]).tap(&:valid?).lineas.first.errors[:cantidad].first

      libra = consumo(lineas: [ { producto_id: productos(:frijol).id, cantidad: "0.25" } ])
      assert libra.guardar, "en libras sí lleva decimales"
    end
  end

  test "filas vacías se ignoran, hace falta al menos una con datos, y un producto repetido se marca" do
    con_tenant(@empresa) do
      vacio = consumo(lineas: [ { producto_id: "", cantidad: "" }, { producto_id: "", cantidad: " " } ])
      refute vacio.guardar
      assert_includes vacio.errors[:base], "Agregue al menos una línea con producto y cantidad"
      assert_equal 1, vacio.filas.size, "vuelve a pintar una fila vacía"

      repetido = consumo(lineas: [ { producto_id: productos(:arroz).id, cantidad: "1" }, { producto_id: "", cantidad: "" },
                                   { producto_id: productos(:arroz).id, cantidad: "2" } ])
      refute repetido.guardar
      assert_equal 2, repetido.filas.size, "conserva las filas con datos"
      assert_match "ya está en otra línea", repetido.filas.last.errors[:producto_id].first

      sin_cantidad = consumo(lineas: [ { producto_id: productos(:arroz).id, cantidad: "" } ])
      refute sin_cantidad.guardar
      assert sin_cantidad.lineas.first.errors.of_kind?(:cantidad, :blank)

      demasiadas = consumo(lineas: Array.new(Inventario::Consumo::MAXIMO_LINEAS + 1) { { producto_id: productos(:arroz).id, cantidad: "1" } })
      refute demasiadas.guardar
      assert_match "hasta 100 líneas", demasiadas.errors[:base].first
    end
  end

  test "bodega inactiva, de otra tienda no permitida, de otra empresa y productos inactivos o ajenos se rechazan" do
    con_tenant(@empresa) do
      inactiva = Bodega.create!(tienda: tiendas(:centro), nombre: "Bodega vieja", activa: false)
      [ inactiva.id, bodegas(:segunda).id, "abc", "99999999999999999999999" ].each do |bodega_id|
        formulario = consumo(bodega_id: bodega_id)
        refute formulario.guardar, bodega_id.to_s
        assert formulario.errors[:bodega_id].any?, bodega_id.to_s
      end

      # El supervisor de la Tienda Centro no ve la Bodega Norte (aunque aquí solo probamos el scope de bodegas).
      supervisor = consumo(bodega_id: bodegas(:norte).id, membresia: membresias(:supervisor))
      refute supervisor.guardar
      assert supervisor.errors[:bodega_id].any?

      productos(:cerveza).update!(activo: false)
      [ productos(:cerveza).id, productos(:clavos).id, "1 OR 1=1", "99999999999999999999999" ].each do |producto_id|
        formulario = consumo(lineas: [ { producto_id: producto_id, cantidad: "1" } ])
        refute formulario.guardar, producto_id.to_s
        assert_equal [ "no existe o está inactivo" ], formulario.lineas.first.errors[:producto_id], producto_id.to_s
      end
    end
    assert_equal 0, sin_tenant { OrdenConsumo.count }
  end

  test "el stock puede quedar en negativo o bajo el mínimo: se registra y se avisa por producto" do
    con_tenant(@empresa) do
      formulario = consumo(lineas: [ { producto_id: productos(:arroz).id, cantidad: "45" },   # queda 5 (mínimo 10)
                                     { producto_id: productos(:cerveza).id, cantidad: "30" }, # queda -6
                                     { producto_id: productos(:frijol).id, cantidad: "1" } ]) # queda 29 (mínimo 20)
      assert formulario.guardar
      avisos = formulario.avisos_de_stock.index_by { |aviso| aviso.producto.codigo }
      assert_equal [ productos(:arroz).codigo, productos(:cerveza).codigo ].sort, avisos.keys.sort
      assert_equal 5_000, avisos[productos(:arroz).codigo].cantidad_milesimas
      assert_equal :bajo_minimo, avisos[productos(:arroz).codigo].estado
      assert avisos[productos(:cerveza).codigo].negativo?
    end
    assert_equal(-6_000, existencia(@centro, productos(:cerveza)))
  end

  test "los números son correlativos por empresa: cada empresa empieza en 1" do
    con_tenant(@empresa) { assert consumo.guardar }
    con_tenant(@empresa) { assert_equal 2, consumo(lineas: [ { producto_id: productos(:arroz).id, cantidad: "1" } ]).tap(&:guardar).orden.numero }

    kardex!(bodegas(:segunda), productos(:clavos), :compra, 10_000, costo_unit_centavos: 2_500)
    ajena = membresias(:cajero_segunda)
    ajena.update!(rol: "admin")
    con_tenant(empresas(:secundaria)) do
      orden = OrdenConsumo.registrar!(bodega: bodegas(:segunda), usuario: usuarios(:cajero_segunda), nota: "Uso interno",
                                      lineas: [ { producto: productos(:clavos), cantidad_milesimas: 1_000 } ]).orden
      assert_equal 1, orden.numero
      assert_equal "OC-000001", orden.referencia
    end
  end

  test "si el número choca (otra orden lo tomó) se reintenta una vez con el siguiente" do
    con_tenant(@empresa) do
      llamadas = 0
      original = OrdenConsumo.method(:siguiente_numero)
      # La primera vez da el número que otra orden acaba de tomar (como si se hubiera leído antes de que se guardara).
      OrdenConsumo.define_singleton_method(:siguiente_numero) { |empresa_id| (llamadas += 1) == 1 ? 1 : original.call(empresa_id) }
      begin
        OrdenConsumo.create!(bodega: @centro, numero: 1, nota: "Otra pestaña")
        registro = OrdenConsumo.registrar!(bodega: @centro, usuario: usuarios(:bodeguero), nota: "Segunda",
                                           lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ])
        assert_equal 2, registro.orden.numero
        assert_equal 1, registro.orden.movimientos.count
      ensure
        OrdenConsumo.singleton_class.remove_method(:siguiente_numero)
      end
      assert_equal 2, llamadas
      assert_equal 2, OrdenConsumo.count
    end
  end

  test "la orden de otra empresa no se ve" do
    con_tenant(@empresa) { assert consumo.guardar }
    kardex!(bodegas(:segunda), productos(:clavos), :compra, 10_000, costo_unit_centavos: 2_500)
    con_tenant(empresas(:secundaria)) do
      OrdenConsumo.registrar!(bodega: bodegas(:segunda), usuario: usuarios(:cajero_segunda), nota: "Uso interno",
                              lineas: [ { producto: productos(:clavos), cantidad_milesimas: 1_000 } ])
    end

    assert_aislado(OrdenConsumo, propia: @empresa, ajena: empresas(:secundaria))
    assert_aislado(OrdenConsumo, propia: empresas(:secundaria), ajena: @empresa)

    # Una bodega de otra empresa no llega al kardex aunque se pase directo.
    con_tenant(@empresa) do
      assert_raises(ArgumentError) do
        OrdenConsumo.registrar!(bodega: bodegas(:segunda), usuario: usuarios(:bodeguero), nota: "Intento",
                                lineas: [ { producto: productos(:clavos), cantidad_milesimas: 1_000 } ])
      end
    end
    assert_equal 1, sin_tenant { OrdenConsumo.where(empresa: @empresa).count }
  end
end
