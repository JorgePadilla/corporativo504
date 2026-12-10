require "test_helper"

# Pos::DemoTicket: cálculo del ticket demo de entrenamiento con invoicehn y cero escrituras a la base. El número
# manual del usuario encabeza el ticket como el correlativo completo de la caja (igual que la factura real).
class Pos::DemoTicketTest < ActiveSupport::TestCase
  setup do
    @modulos_centro = tiendas(:centro).modulos
    @activa_centro = tiendas(:centro).activa?
  end

  teardown do
    # Red de seguridad además de la transacción del test: ningún cambio de módulos ni de actividad debe
    # filtrarse a otras pruebas.
    sin_tenant { tiendas(:centro).update_columns(modulos: @modulos_centro, activa: @activa_centro) }
  end

  def con_demo(activo)
    con_tenant(empresas(:principal)) do
      tiendas(:centro).update!(modulos: { "demo" => activo })
      cajas(:caja1).reload
    end
  end

  def lineas_arroz = [ { producto: productos(:arroz), cantidad_milesimas: 2_000, descuento_centavos: 0 } ]

  test "calcula el correlativo completo y los montos con invoicehn sin guardar nada" do
    con_demo(true)
    conteos = sin_tenant { [ Factura.count, Cotizacion.count, Pago.count, MovimientoInventario.count ] }

    ticket = con_tenant(empresas(:principal)) do
      Pos::DemoTicket.new(caja: cajas(:caja1), numero: "120", lineas: lineas_arroz).calcular!
    end

    assert_equal "120", ticket.numero
    assert_equal "000-001-01-00000120", ticket.correlativo
    assert_equal 1, ticket.lineas.size
    linea = ticket.lineas.first
    assert_equal productos(:arroz), linea.producto
    assert_equal 2_000, linea.cantidad_milesimas
    assert_equal 2150, linea.precio_unit_centavos
    assert_equal 0, linea.descuento_centavos
    assert_equal "Arroz Progreso 1 lb", linea.descripcion
    assert_equal "g15", linea.tipo_isv
    assert_equal 4300, linea.total_centavos

    assert_equal 4300, ticket.total_centavos
    assert_equal 0, ticket.descuento_centavos
    assert_equal 3739, ticket.subtotal_centavos
    assert_equal 0, ticket.subtotal_exento_centavos
    assert_equal 0, ticket.subtotal_exonerado_centavos
    assert_equal 3739, ticket.subtotal_g15_centavos
    assert_equal 0, ticket.subtotal_g18_centavos
    assert_equal 561, ticket.isv15_centavos
    assert_equal 0, ticket.isv18_centavos
    assert_equal "CUARENTA Y TRES LEMPIRAS CON 00/100", ticket.total_en_letras

    # El resumen de invoicehn viaja en el Resultado para el pie del ticket (leyenda de crédito fiscal mixto).
    refute ticket.resumen.mixed_supply?, "solo gravado 15: no es oferta mixta"
    assert_equal "L 37.39", ticket.resumen.credito_fiscal_base.to_s

    assert_equal conteos, sin_tenant { [ Factura.count, Cotizacion.count, Pago.count, MovimientoInventario.count ] }
  end

  test "el resumen marca oferta mixta y la base de crédito fiscal cuando hay exentos y gravados" do
    con_demo(true)
    ticket = con_tenant(empresas(:principal)) do
      Pos::DemoTicket.new(caja: cajas(:caja1), numero: "1", lineas: [
        { producto: productos(:arroz), cantidad_milesimas: 2_000, descuento_centavos: 0 },
        { producto: productos(:frijol), cantidad_milesimas: 1_000, descuento_centavos: 0 }
      ]).calcular!
    end

    # Art. 11 num. 3: mezcla de gravado y exento, y la base de crédito fiscal es solo lo gravado.
    assert ticket.resumen.mixed_supply?
    assert_equal "L 37.39", ticket.resumen.credito_fiscal_base.to_s
  end

  test "un número no numérico va después del prefijo tal cual" do
    con_demo(true)
    ticket = con_tenant(empresas(:principal)) do
      Pos::DemoTicket.new(caja: cajas(:caja1), numero: "D-01", lineas: lineas_arroz).calcular!
    end
    assert_equal "000-001-01-D-01", ticket.correlativo
  end

  test "rechaza la tienda sin el módulo demo y la tienda inactiva" do
    con_demo(false)
    con_tenant(empresas(:principal)) do
      error = assert_raises(Ventas::Error) do
        Pos::DemoTicket.new(caja: cajas(:caja1), numero: "1", lineas: lineas_arroz).calcular!
      end
      assert_match(/demo/, error.message)
    end

    con_demo(true)
    con_tenant(empresas(:principal)) do
      tiendas(:centro).update!(activa: false)
      error = assert_raises(Ventas::Error) do
        Pos::DemoTicket.new(caja: cajas(:caja1), numero: "1", lineas: lineas_arroz).calcular!
      end
      assert_match(/inactiva/, error.message)
    end
  end

  test "la llave demo ausente deja el módulo activo por defecto" do
    con_tenant(empresas(:principal)) do
      tiendas(:centro).update!(modulos: { "inventario" => true, "reportes" => true })
    end
    ticket = con_tenant(empresas(:principal)) do
      Pos::DemoTicket.new(caja: cajas(:caja1), numero: "120", lineas: lineas_arroz).calcular!
    end
    assert_equal "000-001-01-00000120", ticket.correlativo
  end

  test "rechaza número vacío o con caracteres no permitidos" do
    con_demo(true)
    con_tenant(empresas(:principal)) do
      [ "", "   ", "12_A!" ].each do |numero|
        assert_raises(Ventas::Error) do
          Pos::DemoTicket.new(caja: cajas(:caja1), numero: numero, lineas: lineas_arroz).calcular!
        end
      end
    end
  end

  test "rechaza cantidades no enteras para productos por unidad" do
    con_demo(true)
    con_tenant(empresas(:principal)) do
      lineas = [ { producto: productos(:arroz), cantidad_milesimas: 1_500, descuento_centavos: 0 } ]
      error = assert_raises(Ventas::Error) do
        Pos::DemoTicket.new(caja: cajas(:caja1), numero: "1", lineas: lineas).calcular!
      end
      assert_match(/entera/, error.message)
    end
  end

  test "rechaza el carrito vacío" do
    con_demo(true)
    con_tenant(empresas(:principal)) do
      error = assert_raises(Ventas::Error) do
        Pos::DemoTicket.new(caja: cajas(:caja1), numero: "1", lineas: []).calcular!
      end
      assert_match(/Agregue al menos un producto/, error.message)
    end
  end

  test "rechaza el total 0 (descuento igual al valor de la línea)" do
    con_demo(true)
    con_tenant(empresas(:principal)) do
      lineas = [ { producto: productos(:arroz), cantidad_milesimas: 2_000, descuento_centavos: 4300 } ]
      error = assert_raises(Ventas::Error) do
        Pos::DemoTicket.new(caja: cajas(:caja1), numero: "1", lineas: lineas).calcular!
      end
      assert_match(/total del ticket demo/, error.message)
    end
  end

  test "rechaza un producto de otra empresa (defensa en profundidad)" do
    con_demo(true)
    clavos = sin_tenant { productos(:clavos) }
    con_tenant(empresas(:principal)) do
      lineas = [ { producto: clavos, cantidad_milesimas: 1_000, descuento_centavos: 0 } ]
      error = assert_raises(Ventas::Error) do
        Pos::DemoTicket.new(caja: cajas(:caja1), numero: "1", lineas: lineas).calcular!
      end
      assert_match(/no pertenece a la empresa/, error.message)
    end
  end
end
