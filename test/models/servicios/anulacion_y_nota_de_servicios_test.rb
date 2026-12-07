require "test_helper"

# Anulación y nota de crédito de facturas con servicios: la anulación devuelve los insumos que gastó la receta
# (anulacion +) y no mueve stock del servicio; la nota de crédito sobre un servicio no devuelve stock ni insumos.
class ServiciosAnulacionYNotaTest < ActiveSupport::TestCase
  include ServiciosPruebasHelper

  setup do
    @empresa = empresas(:principal)
    @sesion = sesiones_caja(:abierta)
    @guantes = insumo!("GUANTE-M", "Guantes de nitrilo (par)", costo: 450)
    @brocha = insumo!("BROCHA-01", "Brocha de profilaxis", costo: 1_200)
    @limpieza = servicio!("LIMP-01", "Limpieza dental", precio: 80_000, receta: { @guantes => 2_000, @brocha => 1_000 })
    entrada!(@guantes, 10_000)
    entrada!(@brocha, 5_000)
    entrada!(productos(:arroz), 5_000)
  end

  def cobrar!(lineas, **opciones)
    Ventas::Cobrar.new(sesion_caja: @sesion, usuario: usuarios(:cajero)).cobrar!(lineas: lineas, forma: :efectivo, **opciones).factura
  end

  def linea(producto, cantidad = 1_000) = { producto: producto, cantidad_milesimas: cantidad, descuento_centavos: 0 }

  def anular!(factura, motivo: "Error del cajero")
    Facturacion::Anulacion.new(factura: factura, usuario: usuarios(:supervisor)).anular!(motivo: motivo)
  end

  def cliente!
    con_tenant(@empresa) { Cliente.create!(nombre: "Clínica Sonrisas, S. de R.L.", rtn: "08019005123499") }
  end

  def nota!(factura, cantidades)
    Facturacion::NotaCredito.new(factura: factura, sesion_caja: @sesion, usuario: usuarios(:supervisor))
                            .emitir!(cantidades: cantidades, motivo: "Servicio no realizado")
  end

  test "anular la factura devuelve los insumos de la receta con anulacion (+) y el producto como siempre" do
    factura = cobrar!([ linea(@limpieza, 2_000), linea(productos(:arroz), 1_000) ])
    assert_equal 6_000, stock_de(@guantes)

    anular!(factura)

    assert_equal 10_000, stock_de(@guantes)
    assert_equal 5_000, stock_de(@brocha)
    assert_equal 5_000, stock_de(productos(:arroz))
    anulaciones = movimientos_de(factura.numero).select(&:tipo_anulacion?)
    assert_equal [ [ productos(:arroz).id, 1_000 ], [ @guantes.id, 4_000 ], [ @brocha.id, 2_000 ] ],
                 anulaciones.map { |m| [ m.producto_id, m.cantidad_milesimas ] }
    assert_equal [ bodegas(:centro).id ] * 3, anulaciones.map(&:bodega_id)
    assert_equal [ 1_700, 450, 1_200 ], anulaciones.map(&:costo_unit_centavos), "al costo con que salieron"
    assert_equal 0, sin_tenant { MovimientoInventario.where(producto: @limpieza).count }, "el servicio no tiene kardex"
  end

  test "la anulación revierte lo que gastó la receta al vender, aunque la receta haya cambiado después" do
    factura = cobrar!([ linea(@limpieza) ])
    con_tenant(@empresa) { RecetaItem.reemplazar!(@limpieza, [ { insumo: @brocha, cantidad_milesimas: 5_000 } ]) }

    anular!(factura)

    assert_equal 10_000, stock_de(@guantes)
    assert_equal 5_000, stock_de(@brocha)
  end

  test "anular la factura de un servicio sin receta no mueve nada" do
    consulta = servicio!("CONS-01", "Consulta general", precio: 50_000)
    factura = cobrar!([ linea(consulta) ])
    antes = sin_tenant { MovimientoInventario.count }

    anular!(factura)

    con_tenant(@empresa) { assert_predicate factura.reload, :anulada? }
    assert_equal antes, sin_tenant { MovimientoInventario.count }
  end

  test "la anulación no toca consumos internos con la misma referencia (orden de consumo)" do
    factura = cobrar!([ linea(@limpieza) ])
    con_tenant(@empresa) do
      # Solo el encabezado (las reglas de la orden son del frente consumo): basta para el filtro de la anulación.
      orden = OrdenConsumo.new(bodega: bodegas(:centro), usuario: usuarios(:admin), numero: 1, nota: "Uso en consultorio")
      orden.save!(validate: false)
      Inventario::Kardex.registrar!(bodega: bodegas(:centro), producto: @guantes, tipo: :consumo, cantidad_milesimas: -1_000,
                                    referencia: factura.numero, usuario: usuarios(:admin), orden_consumo: orden)
    end

    anular!(factura)

    assert_equal 9_000, stock_de(@guantes), "vuelven los 2 de la receta, no el consumo interno"
  end

  test "nota de crédito sobre un servicio: se emite con sus montos, no devuelve stock ni insumos" do
    factura = cobrar!([ linea(@limpieza), linea(productos(:arroz), 2_000) ], cliente_documento: cliente!.rtn)
    assert_equal 8_000, stock_de(@guantes)

    nota = nota!(factura, { "#{@limpieza.id}-80000" => 1_000 })

    con_tenant(@empresa) do
      assert_predicate nota, :nota_credito?
      assert_equal 80_000, nota.total_centavos
      assert_equal [ @limpieza.id ], nota.items.pluck(:producto_id)
      assert_equal 2 * 450 + 1_200, nota.items.sole.costo_unit_centavos, "acredita el costo que se facturó"
      assert_equal 80_000, nota.pagos.sole.monto_centavos
    end
    assert_empty movimientos_de(nota.numero), "ni el servicio ni sus insumos vuelven"
    assert_equal 8_000, stock_de(@guantes)
    assert_equal 4_000, stock_de(@brocha)

    # Lo demás de la factura se devuelve como siempre.
    otra = nota!(factura, { "#{productos(:arroz).id}-2150" => 1_000 })
    assert_equal [ [ "devolucion", productos(:arroz).id, 1_000 ] ],
                 movimientos_de(otra.numero).map { |m| [ m.tipo, m.producto_id, m.cantidad_milesimas ] }
  end

  test "anular la nota de crédito de un servicio no mueve stock" do
    factura = cobrar!([ linea(@limpieza) ], cliente_documento: cliente!.rtn)
    nota = nota!(factura, { "#{@limpieza.id}-80000" => 1_000 })
    antes = sin_tenant { MovimientoInventario.count }

    anular!(nota, motivo: "Nota por error")

    con_tenant(@empresa) { assert_predicate nota.reload, :anulada? }
    assert_equal antes, sin_tenant { MovimientoInventario.count }
    assert_equal 8_000, stock_de(@guantes)
  end
end
