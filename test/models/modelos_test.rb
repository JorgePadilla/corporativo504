require "test_helper"

class ModelosTest < ActiveSupport::TestCase
  MODELOS_TENANT = [ Tienda, Caja, Bodega, Producto, Existencia, MovimientoInventario, Cliente, CaiRango,
                     SerieDocumento, SesionCaja, MovimientoCaja, Factura, FacturaItem, Pago, CierreSesion,
                     VentaDiaria, NotaCreditoDiaria ].freeze

  test "todo modelo de negocio es tenant; Usuario, Membresia, SesionUsuario y Empresa no" do
    MODELOS_TENANT.each { |modelo| assert modelo.respond_to?(:scoped_by_tenant?) && modelo.scoped_by_tenant?, modelo.name }
    [ Usuario, Membresia, SesionUsuario, Empresa ].each do |modelo|
      refute modelo.respond_to?(:scoped_by_tenant?) && modelo.scoped_by_tenant?, modelo.name
    end
  end

  test "sin tenant fijado, consultar un modelo de negocio falla en voz alta" do
    assert_raises(ActsAsTenant::Errors::NoTenantSet) { Producto.count }
    assert_equal 2, Membresia.where(usuario: usuarios(:dueno)).count # no tenant: se lee sin empresa
  end

  test "aislamiento entre empresas en los modelos con fixtures" do
    [ Tienda, Caja, Bodega, Producto, CaiRango, SesionCaja ].each do |modelo|
      assert_aislado(modelo, propia: empresas(:principal), ajena: empresas(:secundaria))
      assert_aislado(modelo, propia: empresas(:secundaria), ajena: empresas(:principal))
    end
  end

  test "enums con los valores del CHECK" do
    assert_equal({ "factura" => "01", "nota_credito" => "06", "nota_debito" => "07" }, CaiRango.tipo_documentos)
    assert_equal %w[admin supervisor cajero bodeguero contador], Membresia.roles.values
    assert_equal %w[compra venta ajuste traslado_salida traslado_entrada devolucion anulacion consumo], MovimientoInventario.tipos.values
    assert_predicate cai_rangos(:caja1_nota_credito), :nota_credito?
    assert_predicate productos(:frijol), :isv_exento?
    refute Membresia.new(rol: "gerente").valid?
  end

  test "SesionCaja.abierta y CaiRango.vigentes" do
    con_tenant(empresas(:principal)) do
      assert_equal [ sesiones_caja(:abierta) ], SesionCaja.abierta.to_a
      assert_equal sesiones_caja(:abierta), cajas(:caja1).sesion_abierta
      refute_includes CaiRango.vigentes, cai_rangos(:caja_norte_vencido)
      assert_includes CaiRango.vigentes, cai_rangos(:caja1_factura)
      assert cai_rangos(:caja2_factura).por_vencer?(0)
      refute cai_rangos(:caja1_factura).por_vencer?(0)
      assert_equal 4_990, cai_rangos(:caja1_factura).disponibles(10)
    end
  end

  test "módulos por tienda (JSON)" do
    con_tenant(empresas(:principal)) do
      assert tiendas(:centro).modulo?("inventario")
      assert tiendas(:centro).modulo?(:reportes)
      refute tiendas(:norte).modulo?("reportes")
    end
  end

  test "identificador de invoicehn de la caja" do
    con_tenant(empresas(:principal)) do
      assert_equal "000-001-01", cajas(:caja1).identificador
      assert_equal "000-001-06", cajas(:caja1).identificador(:nota_credito)
      assert_equal "001-001-01", cajas(:caja_norte).identificador("01")
    end
  end

  test "el emisor de la empresa está completo para invoicehn" do
    con_tenant(empresas(:principal)) do
      emisor = empresas(:principal).emisor(tienda: tiendas(:norte))

      assert_empty emisor.missing_fields
      assert_predicate emisor, :branch?
    end
  end

  test "pago en efectivo: recibido = monto + vuelto, los dos o ninguno" do
    con_tenant(empresas(:principal)) do
      pago = Pago.new(forma: "efectivo", monto_centavos: 8_550, efectivo_recibido_centavos: 10_000, vuelto_centavos: 1_450)
      pago.valid?
      assert_empty pago.errors[:vuelto_centavos]

      pago.vuelto_centavos = 1_000
      pago.valid?
      assert_not_empty pago.errors[:vuelto_centavos]

      pago = Pago.new(forma: "tarjeta", monto_centavos: 100, efectivo_recibido_centavos: 100, vuelto_centavos: 0)
      pago.valid?
      assert_not_empty pago.errors[:vuelto_centavos]
    end
  end

  test "membresía con tienda de otra empresa no es válida" do
    membresia = Membresia.new(usuario: usuarios(:sin_membresia), empresa: empresas(:principal), rol: "cajero",
                              tienda_id: tiendas(:segunda).id)

    refute membresia.valid?
    assert_not_empty membresia.errors[:tienda_id]
  end
end
