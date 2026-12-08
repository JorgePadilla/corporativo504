require "test_helper"

# Los demos de prospectos (db/seeds/*.rb) cargan, se pueden correr dos veces y dejan lo que el video muestra.
class SemillasDemoTest < ActiveSupport::TestCase
  test "llantera: QR de 100x50, catálogo con códigos seguros para la pistola, recetas y dos medidas bajo el mínimo" do
    2.times { capture_io { load Rails.root.join("db/seeds/llantera.rb") } }

    empresa = Empresa.find_by!(rtn: "05019026000031")
    assert_equal %w[qr 100x50 MURCIELAGO], empresa.values_at(:formato_etiqueta, :tamano_etiqueta, :clave_costo)
    con_tenant(empresa) do
      assert_equal 32, Producto.count
      assert_equal [ 1, 8, 2 ], [ Compra.count, Factura.count, Tienda.count ]
      assert_equal %w[PR01 PR02 PR03], Proveedor.activos.order(:codigo).pluck(:codigo)
      compra = Compra.sole
      assert_equal [ "PR01", "Distribuidora de Llantas del Norte" ], [ compra.proveedor_registrado.codigo, compra.proveedor ]
      assert Producto.con_stock.all? { |p| Etiquetas::Simbolo.seguro_para_pistola?(p.codigo) }
      assert_equal %w[LL2055516HK LL2657016GY], Producto.bajo_minimo_en(Bodega.all).con_stock.order(:codigo).pluck(:codigo)
      valvulas = Existencia.find_by!(producto: Producto.find_by!(codigo: "ACVALVULA"))
      assert_equal 290_000, valvulas.cantidad_milesimas # 200 iniciales + 100 de la compra − 10 montajes

      # Llantas: medida y condición; "205/55" encuentra las tres (dos marcas y la usada). El proveedor de la compra.
      assert_equal %w[LL2055516HK LL2055516MI LU2055516US], Producto.buscar("205/55").order(:codigo).pluck(:codigo)
      assert_equal %w[LU2055516US LU2657016US], Producto.where(condicion: "usada").order(:codigo).pluck(:codigo)
      assert Producto.where(codigo: "LU2055516US").first.isv_g15?
      assert_equal "PR01", Compra.first.proveedor_registrado.codigo
      assert_equal [ 1, 2, 77_250 ], [ CajaChica.count, MovimientoCajaChica.count, CajaChica.first.saldo_centavos ] # L 1,000 − 85 − 142.50
    end
  end

  test "clínica dental: sigue cargando" do
    2.times { capture_io { load Rails.root.join("db/seeds/clinica_dental.rb") } }
    con_tenant(Empresa.find_by!(rtn: "08019024000017")) { assert_equal 6, Factura.count }
  end
end
