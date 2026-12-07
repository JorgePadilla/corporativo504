require "test_helper"

# Venta de servicios (clínica): la línea del servicio no mueve stock; su receta registra `consumo` de cada insumo
# desde la bodega de la caja, con la referencia de la factura, en la transacción del cobro.
class ServiciosVentaTest < ActiveSupport::TestCase
  include ServiciosPruebasHelper

  setup do
    @empresa = empresas(:principal)
    @sesion = sesiones_caja(:abierta) # Caja 1, cajero, Bodega Centro
    @guantes = insumo!("GUANTE-M", "Guantes de nitrilo (par)", costo: 450)
    @brocha = insumo!("BROCHA-01", "Brocha de profilaxis", costo: 1_200)
    @limpieza = servicio!("LIMP-01", "Limpieza dental", precio: 80_000, receta: { @guantes => 2_000, @brocha => 1_000 })
  end

  def cobrar!(lineas, usuario: usuarios(:cajero), **opciones)
    Ventas::Cobrar.new(sesion_caja: @sesion, usuario: usuario).cobrar!(lineas: lineas, forma: :efectivo, **opciones)
  end

  def linea(producto, cantidad = 1_000) = { producto: producto, cantidad_milesimas: cantidad, descuento_centavos: 0 }

  test "un servicio con receta resta los insumos con movimientos consumo y la referencia de la factura" do
    entrada!(@guantes, 10_000)
    entrada!(@brocha, 5_000)

    resultado = cobrar!([ linea(@limpieza) ])
    factura = resultado.factura

    movimientos = movimientos_de(factura.numero)
    assert_equal [ [ "consumo", @guantes.id, -2_000 ], [ "consumo", @brocha.id, -1_000 ] ],
                 movimientos.map { |m| [ m.tipo, m.producto_id, m.cantidad_milesimas ] }
    assert_equal [ bodegas(:centro).id ] * 2, movimientos.map(&:bodega_id)
    assert_equal [ "Receta de Limpieza dental" ] * 2, movimientos.map(&:nota)
    assert_equal [ usuarios(:cajero).id ] * 2, movimientos.map(&:usuario_id)
    assert_equal [ 450, 1_200 ], movimientos.map(&:costo_unit_centavos), "al costo promedio del insumo"
    assert_equal 8_000, stock_de(@guantes)
    assert_equal 4_000, stock_de(@brocha)
    assert_equal 0, sin_tenant { Existencia.where(producto: @limpieza).count }, "el servicio no lleva existencias"
    assert_empty resultado.stock_negativo

    con_tenant(@empresa) do
      item = factura.items.sole
      assert_equal @limpieza.id, item.producto_id
      assert_equal 80_000, factura.total_centavos
      assert_equal 2 * 450 + 1_200, item.costo_unit_centavos, "costo de la línea = costo de la receta"
    end
  end

  test "un servicio sin receta no mueve el inventario y su costo es 0" do
    consulta = servicio!("CONS-01", "Consulta general", precio: 50_000)
    antes = sin_tenant { [ MovimientoInventario.count, Existencia.count ] }

    factura = cobrar!([ linea(consulta) ]).factura

    assert_equal antes, sin_tenant { [ MovimientoInventario.count, Existencia.count ] }
    con_tenant(@empresa) do
      assert_equal 50_000, factura.total_centavos
      assert_equal 0, factura.items.sole.costo_unit_centavos
    end
  end

  test "venta mixta: el servicio gasta su receta y el producto se vende con kardex venta" do
    entrada!(@guantes, 10_000)
    entrada!(@brocha, 5_000)
    entrada!(productos(:arroz), 3_000)

    factura = cobrar!([ linea(@limpieza, 2_000), linea(productos(:arroz), 1_000) ]).factura

    resumen = movimientos_de(factura.numero).map { |m| [ m.tipo, m.producto_id, m.cantidad_milesimas ] }
    assert_equal [ [ "consumo", @guantes.id, -4_000 ], [ "consumo", @brocha.id, -2_000 ], [ "venta", productos(:arroz).id, -1_000 ] ],
                 resumen
    assert_equal 6_000, stock_de(@guantes)
    assert_equal 3_000, stock_de(@brocha)
    assert_equal 2_000, stock_de(productos(:arroz))
    con_tenant(@empresa) do
      costos = factura.items.order(:id).pluck(:costo_unit_centavos)
      assert_equal [ 2 * 450 + 1_200, 1_700 ], costos, "servicio: su receta; producto: su costo promedio"
      assert_equal 2 * 80_000 + 2_150, factura.total_centavos
    end
  end

  test "cantidades decimales de la receta se redondean medio hacia arriba, en enteros" do
    gel = insumo!("GEL-FL", "Gel de flúor (ml)", costo: 333, unidad: "LB")
    aplicacion = servicio!("FLUOR-01", "Aplicación de flúor", precio: 30_000, receta: { gel => 333 }) # 0.333 por servicio
    entrada!(gel, 10_000)

    # 3 servicios × 0.333 = 0.999
    factura = cobrar!([ linea(aplicacion, 3_000) ]).factura
    assert_equal [ -999 ], movimientos_de(factura.numero).map(&:cantidad_milesimas)

    # Costo por unidad del servicio: 333 × 0.333 = 110.889 → 111 centavos.
    con_tenant(@empresa) { assert_equal 111, factura.items.sole.costo_unit_centavos }

    # Media unidad de un servicio que gasta 0.001: 0.0005 se redondea hacia arriba.
    pizca = servicio!("PIZCA-01", "Pizca", precio: 1_000, receta: { gel => 1 })
    con_tenant(@empresa) { pizca.update!(unidad: "LB") } # por libra: admite media unidad
    factura = cobrar!([ linea(pizca, 500) ]).factura
    assert_equal [ -1 ], movimientos_de(factura.numero).map(&:cantidad_milesimas), "0.5 × 0.001 = 0.0005 → 0.001"

    factura = cobrar!([ linea(pizca, 400) ]).factura
    assert_empty movimientos_de(factura.numero), "0.4 × 0.001 = 0.0004 → 0: no se registra un movimiento en cero"
  end

  test "los insumos pueden quedar en negativo y el resultado lo avisa" do
    entrada!(@guantes, 1_000) # solo un par

    resultado = cobrar!([ linea(@limpieza) ])

    assert_equal(-1_000, stock_de(@guantes))
    assert_equal(-1_000, stock_de(@brocha))
    assert_equal [ @guantes.id, @brocha.id ].sort, resultado.stock_negativo.map(&:producto_id).sort
    assert_equal [ -1_000 ], resultado.stock_negativo.select { |e| e.producto_id == @guantes.id }.map(&:cantidad_milesimas)
  end

  test "dos líneas que gastan el mismo insumo: el aviso trae la existencia final, una sola vez" do
    consulta = servicio!("CONS-02", "Revisión", precio: 20_000, receta: { @guantes => 1_000 })

    resultado = cobrar!([ linea(@limpieza), linea(consulta) ])

    guantes = resultado.stock_negativo.select { |e| e.producto_id == @guantes.id }
    assert_equal [ -3_000 ], guantes.map(&:cantidad_milesimas)
    assert_equal(-3_000, stock_de(@guantes))
  end

  test "un insumo desactivado después de armar la receta se gasta igual" do
    con_tenant(@empresa) { @brocha.update!(activo: false) }

    factura = cobrar!([ linea(@limpieza) ]).factura

    assert_equal [ @guantes.id, @brocha.id ], movimientos_de(factura.numero).map(&:producto_id)
  end

  test "un servicio inactivo no se vende y no deja nada" do
    con_tenant(@empresa) { @limpieza.update!(activo: false) }
    antes = sin_tenant { [ Factura.count, MovimientoInventario.count ] }

    error = assert_raises(Ventas::Error) { cobrar!([ linea(@limpieza) ]) }
    assert_match "Limpieza dental está desactivado", error.message
    assert_equal antes, sin_tenant { [ Factura.count, MovimientoInventario.count ] }
  end

  test "una caja con la bodega inactiva no cobra un servicio" do
    con_tenant(@empresa) { bodegas(:centro).update_columns(activa: false) }

    assert_raises(Ventas::Error) { cobrar!([ linea(@limpieza) ]) }
    assert_equal 0, sin_tenant { Factura.count }
  end

  test "reenvío con el mismo token: una sola factura y un solo consumo" do
    token = "token-de-prueba-servicio-0001"
    primera = cobrar!([ linea(@limpieza) ], token_cobro: token)
    segunda = cobrar!([ linea(@limpieza) ], token_cobro: token)

    assert_predicate segunda, :repetida?
    assert_equal primera.factura.id, segunda.factura.id
    assert_equal 2, movimientos_de(primera.factura.numero).size
    assert_equal(-2_000, stock_de(@guantes))
  end

  test "una receta enorme por una cantidad enorme se rechaza antes de emitir" do
    con_tenant(@empresa) { RecetaItem.where(producto: @limpieza, insumo: @guantes).sole.update!(cantidad_milesimas: 999_999_999) }

    error = assert_raises(Ventas::Error) { cobrar!([ linea(@limpieza, 2_000) ]) }
    assert_match "gasta demasiado de Guantes de nitrilo (par)", error.message
    assert_equal 0, sin_tenant { Factura.count }
    assert_equal 0, con_tenant(@empresa) { SerieDocumento.ultimo_numero(cajas(:caja1), :factura) }, "no consume número"
  end

  test "si falla el consumo, no queda factura, ni pago, ni kardex" do
    # Respaldo: un insumo que llegara a ser servicio (las reglas no lo dejan; se fuerza con update_columns).
    con_tenant(@empresa) { @brocha.update_columns(servicio: true) }
    antes = sin_tenant { [ Factura.count, Pago.count, MovimientoInventario.count ] }

    error = assert_raises(Ventas::Error) { cobrar!([ linea(@limpieza) ]) }
    assert_match "usa Brocha de profilaxis, que es un servicio", error.message
    assert_equal antes, sin_tenant { [ Factura.count, Pago.count, MovimientoInventario.count ] }
  end
end
