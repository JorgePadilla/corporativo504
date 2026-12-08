require "test_helper"

# Esquema de la llantera (cliente 2): proveedores, medida y condición, clave del costo, conteos y caja chica.
class LlanteraDatosTest < ActiveSupport::TestCase
  setup do
    @principal = empresas(:principal)
    @secundaria = empresas(:secundaria)
  end

  test "proveedor: código en mayúsculas, solo letras y números, único por empresa" do
    con_tenant(@principal) do
      proveedor = Proveedor.create!(codigo: " pr01 ", nombre: "  Llantas   del Norte ")
      assert_equal "PR01", proveedor.codigo
      assert_equal "Llantas del Norte", proveedor.nombre
      assert_equal "PR01 · Llantas del Norte", proveedor.opcion

      repetido = Proveedor.new(codigo: "pr01", nombre: "Otro")
      refute repetido.valid?
      assert repetido.errors.of_kind?(:codigo, :taken)

      con_guion = Proveedor.new(codigo: "PR-01", nombre: "Otro")
      refute con_guion.valid?
      assert con_guion.errors.key?(:codigo)
    end
    # El mismo código en otra empresa sí se puede.
    con_tenant(@secundaria) { assert Proveedor.create!(codigo: "PR01", nombre: "Distribuidora SPS").persisted? }
  end

  test "aislamiento de las tablas nuevas" do
    datos = ->(empresa, tienda, bodega, usuario) do
      con_tenant(empresa) do
        Proveedor.create!(codigo: "P1", nombre: "Proveedor #{empresa.id}")
        conteo = ConteoInventario.create!(bodega:, iniciado_por: usuario)
        conteo.lineas.create!(producto: Producto.first, contado_milesimas: 2_000)
        caja = CajaChica.create!(tienda:, fondo_centavos: 100_000)
        caja.movimientos.create!(tipo: :gasto, categoria: "limpieza", monto_centavos: 5_000, descripcion: "Escoba",
                                 usuario:)
      end
    end
    datos.(@principal, tiendas(:centro), bodegas(:centro), usuarios(:admin))
    datos.(@secundaria, tiendas(:segunda), bodegas(:segunda), usuarios(:dueno))

    [ Proveedor, ConteoInventario, ConteoLinea, CajaChica, MovimientoCajaChica ].each do |modelo|
      assert_aislado(modelo, propia: @principal, ajena: @secundaria)
    end
  end

  test "compra con proveedor registrado y el nombre como texto" do
    con_tenant(@principal) do
      proveedor = Proveedor.create!(codigo: "PR01", nombre: "Llantas del Norte")
      compra = Compra.create!(bodega: bodegas(:centro), proveedor: proveedor.nombre, proveedor_registrado: proveedor)
      assert_equal proveedor, compra.reload.proveedor_registrado
      assert_equal [ compra ], proveedor.compras.to_a
      assert_raises(ActiveRecord::RecordNotDestroyed) { proveedor.destroy! }
    end
  end

  test "producto: medida en mayúsculas y condición nueva o usada" do
    con_tenant(@principal) do
      producto = productos(:arroz)
      producto.update!(medida: " 205/55r16 ", condicion: "usada")
      assert_equal "205/55R16", producto.medida
      assert producto.condicion_usada?

      producto.update!(medida: " ", condicion: nil)
      assert_nil producto.medida
      assert_nil producto.condicion

      producto.condicion = "reencauchada"
      refute producto.valid?
      assert_raises(ActiveRecord::StatementInvalid) { producto.update_column(:condicion, "reencauchada") }
    end
  end

  test "clave del costo: 10 letras distintas y el costo cifrado" do
    empresa = @principal
    assert_nil empresa.costo_en_clave(175_000)

    empresa.clave_costo = "murcielago"
    assert empresa.valid?, empresa.errors.full_messages.to_sentence
    assert_equal "MURCIELAGO", empresa.clave_costo
    # 1→M 2→U 3→R 4→C 5→I 6→E 7→L 8→A 9→G 0→O; solo lempiras enteros.
    assert_equal "MLIO", empresa.costo_en_clave(175_099)
    assert_equal "O", empresa.costo_en_clave(50)

    empresa.clave_costo = "MURCIELAGA"
    refute empresa.valid?
    empresa.clave_costo = "ABC"
    refute empresa.valid?
  end

  test "conteo: estados y restricciones de la base" do
    con_tenant(@principal) do
      conteo = ConteoInventario.create!(bodega: bodegas(:centro), iniciado_por: usuarios(:bodeguero))
      assert conteo.estado_abierto?
      assert_equal "CONTEO-#{conteo.id}", conteo.referencia

      linea = conteo.lineas.create!(producto: productos(:arroz), contado_milesimas: 3_000)
      assert_nil linea.diferencia_milesimas
      linea.update!(sistema_milesimas: 5_000)
      assert_equal(-2_000, linea.diferencia_milesimas)
      refute conteo.lineas.build(producto: productos(:arroz)).valid?

      # Cerrado sin fecha de cierre, o aplicado sin quién lo aplicó: la base lo rechaza.
      assert_raises(ActiveRecord::StatementInvalid) { conteo.update_column(:estado, "cerrado") }
      conteo.update_columns(estado: "cerrado", cerrado_at: Time.current)
      assert_raises(ActiveRecord::StatementInvalid) { conteo.update_columns(estado: "aplicado", aplicado_at: Time.current) }
      assert_raises(ActiveRecord::StatementInvalid) { linea.update_column(:contado_milesimas, -1) }
    end
  end

  test "caja chica: una por tienda y el saldo" do
    con_tenant(@principal) do
      caja = CajaChica.create!(tienda: tiendas(:centro), fondo_centavos: 100_000)
      refute CajaChica.new(tienda: tiendas(:centro), fondo_centavos: 50_000).valid?

      usuario = usuarios(:admin)
      caja.movimientos.create!(tipo: :gasto, categoria: "combustible", monto_centavos: 30_000, descripcion: "Moto", usuario:)
      caja.movimientos.create!(tipo: :reposicion, monto_centavos: 20_000, descripcion: "Reposición", usuario:)
      caja.movimientos.create!(tipo: :ajuste, monto_centavos: -1_500, descripcion: "Faltante del arqueo", usuario:)
      assert_equal 100_000 - 30_000 + 20_000 - 1_500, caja.saldo_centavos

      sin_categoria = caja.movimientos.build(tipo: :gasto, monto_centavos: 100, descripcion: "x", usuario:)
      refute sin_categoria.valid?
      negativo = caja.movimientos.build(tipo: :gasto, categoria: "otro", monto_centavos: -100, descripcion: "x", usuario:)
      refute negativo.valid?
      assert_raises(ActiveRecord::StatementInvalid) do
        MovimientoCajaChica.insert!({ empresa_id: @principal.id, caja_chica_id: caja.id, usuario_id: usuario.id,
                                      tipo: "gasto", monto_centavos: 100, descripcion: "sin categoría" })
      end
    end
  end

  test "tamaño de etiqueta 4x6 (100x150) para la impresora grande" do
    empresa = @principal
    empresa.update!(tamano_etiqueta: "100x150")
    assert empresa.reload.etiqueta_100x150?
    empresa.tamano_etiqueta = "200x100"
    refute empresa.valid?
    assert_raises(ActiveRecord::StatementInvalid) { empresa.update_column(:tamano_etiqueta, "200x100") }
  end
end
