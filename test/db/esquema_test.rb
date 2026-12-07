require "test_helper"

# El esquema de db/structure.sql conserva lo que schema.rb perdería: vistas, índices parciales,
# CHECKs y COLLATE NOCASE. Si una migración los rompe, falla aquí.
class EsquemaTest < ActiveSupport::TestCase
  def sql(consulta) = ActiveRecord::Base.connection.select_value(consulta)

  def definicion(tipo, nombre)
    sql("SELECT sql FROM sqlite_master WHERE type = '#{tipo}' AND name = '#{nombre}'").to_s
  end

  test "existen las vistas de reportes" do
    %w[v_cierre_sesion v_ventas_diarias v_notas_credito_diarias].each do |vista|
      assert_predicate definicion("view", vista), :present?, "Falta la vista #{vista}"
    end
    assert_includes definicion("view", "v_cierre_sesion"), "devoluciones_efectivo"
  end

  test "una sola sesión abierta por caja (índice único parcial)" do
    indice = definicion("index", "una_sesion_abierta")

    assert_match(/CREATE UNIQUE INDEX/i, indice)
    assert_match(/WHERE cerrada_at IS NULL/i, indice)

    assert_raises(ActiveRecord::RecordNotUnique) do
      con_tenant(empresas(:principal)) do
        SesionCaja.create!(caja: cajas(:caja1), usuario: usuarios(:supervisor), fondo_inicial_centavos: 0)
      end
    end
  end

  test "el correo de usuario no distingue mayúsculas (COLLATE NOCASE)" do
    assert_match(/"email" varchar COLLATE "?NOCASE"?/i, definicion("table", "usuarios"))
    assert_equal usuarios(:admin).id, sql("SELECT id FROM usuarios WHERE email = 'ADMIN@principal.test'")
  end

  test "los CHECK del esquema existen" do
    {
      "empresas" => %w[empresas_rtn_14],
      "tiendas" => %w[tiendas_establecimiento_3 tiendas_plan tiendas_modulos_json],
      "membresias" => %w[membresias_rol],
      "cajas" => %w[cajas_punto_emision_3],
      "productos" => %w[productos_tipo_isv productos_precio_no_negativo],
      "movimientos_inventario" => %w[movimientos_inventario_tipo movimientos_inventario_signo],
      "cai_rangos" => %w[cai_rangos_tipo_documento cai_rangos_rango],
      "facturas" => %w[facturas_numero_19 facturas_estado facturas_anulacion_completa facturas_documento_json],
      "pagos" => %w[pagos_forma pagos_monto_positivo pagos_efectivo_y_vuelto],
      "movimientos_caja" => %w[movimientos_caja_tipo movimientos_caja_monto_positivo]
    }.each do |tabla, checks|
      ddl = definicion("table", tabla)
      checks.each { |check| assert_includes ddl, "CONSTRAINT #{check} CHECK", "Falta #{check} en #{tabla}" }
    end
  end

  test "los CHECK rechazan datos inválidos en la base" do
    conexion = ActiveRecord::Base.connection
    empresa = empresas(:principal).id
    tienda = tiendas(:centro).id

    assert_raises(ActiveRecord::StatementInvalid) do
      conexion.execute("INSERT INTO tiendas (empresa_id, nombre, establecimiento, created_at, updated_at) " \
                       "VALUES (#{empresa}, 'X', '12', datetime(), datetime())")
    end
    assert_raises(ActiveRecord::StatementInvalid) do
      conexion.execute("INSERT INTO movimientos_inventario (empresa_id, bodega_id, producto_id, tipo, cantidad_milesimas, " \
                       "created_at, updated_at) VALUES (#{empresa}, #{bodegas(:centro).id}, #{productos(:arroz).id}, " \
                       "'venta', 1000, datetime(), datetime())")
    end
    assert_raises(ActiveRecord::StatementInvalid) do
      conexion.execute("INSERT INTO membresias (usuario_id, empresa_id, rol, created_at, updated_at) " \
                       "VALUES (#{usuarios(:sin_membresia).id}, #{empresa}, 'gerente', datetime(), datetime())")
    end
    assert_equal tienda, tiendas(:centro).id
  end

  test "pagos: efectivo recibido y vuelto van juntos y cuadran" do
    ddl = definicion("table", "pagos")

    assert_includes ddl, "efectivo_recibido_centavos = monto_centavos + vuelto_centavos"
    assert_includes ddl, "efectivo_recibido_centavos IS NULL AND vuelto_centavos IS NULL"
  end

  test "únicos de establecimiento por empresa y punto de emisión por tienda" do
    indices = ActiveRecord::Base.connection.indexes("tiendas").select(&:unique).map(&:columns)
    assert_includes indices, %w[empresa_id establecimiento]

    indices = ActiveRecord::Base.connection.indexes("cajas").select(&:unique).map(&:columns)
    assert_includes indices, %w[tienda_id punto_emision]
  end

  test "las columnas de dinero y cantidades son INTEGER" do
    ActiveRecord::Base.connection.tables.each do |tabla|
      ActiveRecord::Base.connection.columns(tabla).each do |columna|
        next unless columna.name.end_with?("_centavos", "_milesimas")

        assert_equal :integer, columna.type, "#{tabla}.#{columna.name} debe ser INTEGER"
      end
    end
  end

  test "todas las tablas de negocio llevan empresa_id" do
    # Active Storage es de Rails: un archivo queda aislado por el registro al que se adjunta (p. ej. la foto de una
    # Compra, que sí tiene empresa_id) y solo se sirve a través de él.
    globales = %w[empresas usuarios sesiones_usuario schema_migrations ar_internal_metadata
                  active_storage_blobs active_storage_attachments active_storage_variant_records]
    (ActiveRecord::Base.connection.tables - globales).each do |tabla|
      assert ActiveRecord::Base.connection.column_exists?(tabla, :empresa_id), "#{tabla} no tiene empresa_id"
    end
  end
end
