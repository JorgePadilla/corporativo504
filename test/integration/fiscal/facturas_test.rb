require "test_helper"

# Pantallas de facturas (índice con filtros, detalle, reimpresión, anulación) y de salud del CAI, con la matriz de
# permisos de docs/DECISIONES.md y el aislamiento entre empresas.
class FiscalFacturasTest < ActionDispatch::IntegrationTest
  setup do
    @empresa = empresas(:principal)
    @cliente = con_tenant(@empresa) { Cliente.create!(nombre: "Distribuidora del Norte, S.A.", rtn: "05019005123499") }
    # De la cajera (Caja 1, Tienda Centro).
    @propia = emitir!(sesiones_caja(:abierta), usuarios(:cajero), cliente: @cliente)
    # Otro turno de la misma tienda (Caja 2, el admin).
    @sesion_caja2 = con_tenant(@empresa) { SesionCaja.create!(caja: cajas(:caja2), usuario: usuarios(:admin)) }
    @ajena = emitir!(@sesion_caja2, usuarios(:admin), lineas: [ { producto: productos(:cerveza), cantidad_milesimas: 2_000 } ])
    # De la otra empresa: no debe verse nunca.
    @cliente_ajeno = con_tenant(empresas(:secundaria)) { Cliente.create!(nombre: "Constructora Guamilito", rtn: "05019005123488") }
    @otra_empresa = emitir!(sesiones_caja(:segunda_abierta), usuarios(:cajero_segunda), cliente: @cliente_ajeno,
                            lineas: [ { producto: productos(:clavos), cantidad_milesimas: 1_000 } ])
  end

  def emitir!(sesion, usuario, lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ], cliente: nil)
    Facturacion::Emision.new(sesion_caja: sesion, usuario: usuario).emitir!(tipo: :factura, lineas: lineas, cliente: cliente)
  end

  def numeros_en_tabla = css_select("#facturas tbody a.cifra").map(&:text)

  test "supervisor: índice de hoy con las facturas de su tienda, sin nada de la otra empresa" do
    iniciar_sesion(usuarios(:supervisor))
    get fiscal_root_path
    assert_response :success
    assert_equal [ @ajena.numero, @propia.numero ], numeros_en_tabla
    assert_select "#totales-facturas", text: /L 81.50/ # cifras de ventas: supervisor sí (21.50 + 60.00)
    assert_respuesta_aislada(productos(:clavos).nombre, @cliente_ajeno.nombre, @cliente_ajeno.rtn)
  end

  test "filtros: caja, tipo, estado, búsqueda y fechas" do
    iniciar_sesion(usuarios(:admin))

    get fiscal_facturas_path(caja_id: cajas(:caja2).id)
    assert_equal [ @ajena.numero ], numeros_en_tabla

    get fiscal_facturas_path(q: "Distribuidora")
    assert_equal [ @propia.numero ], numeros_en_tabla
    get fiscal_facturas_path(q: "5019005123499")
    assert_equal [ @propia.numero ], numeros_en_tabla

    get fiscal_facturas_path(tipo: "nota_credito")
    assert_empty numeros_en_tabla

    Facturacion::Anulacion.new(factura: @ajena, usuario: usuarios(:admin)).anular!(motivo: "Error")
    get fiscal_facturas_path(estado: "anulada")
    assert_equal [ @ajena.numero ], numeros_en_tabla
    get fiscal_facturas_path(estado: "emitida", tipo: "factura")
    assert_equal [ @propia.numero ], numeros_en_tabla

    get fiscal_facturas_path(desde: (Date.current - 3).iso8601, hasta: (Date.current - 1).iso8601)
    assert_empty numeros_en_tabla

    # Valores fuera de lo permitido se ignoran (otra empresa, enum inválido).
    get fiscal_facturas_path(caja_id: cajas(:caja_segunda).id, estado: "borrada", tipo: "07")
    assert_equal [ @ajena.numero, @propia.numero ], numeros_en_tabla
    assert_respuesta_aislada(productos(:clavos).nombre, @cliente_ajeno.nombre)
  end

  test "cajero: ve y reimprime solo las facturas de sus turnos, sin cifras de ventas" do
    iniciar_sesion(usuarios(:cajero))
    get fiscal_facturas_path
    assert_response :success
    assert_equal [ @propia.numero ], numeros_en_tabla
    assert_select "#totales-facturas", count: 0

    get fiscal_factura_path(@propia)
    assert_response :success
    assert_select "#anular-factura", count: 0
    get fiscal_imprimir_factura_path(@propia)
    assert_response :success

    get fiscal_factura_path(@ajena)
    assert_response :forbidden
    get fiscal_imprimir_factura_path(@ajena)
    assert_response :forbidden
  end

  test "bodeguero: sin acceso a facturas ni al CAI" do
    iniciar_sesion(usuarios(:bodeguero))
    [ fiscal_root_path, fiscal_factura_path(@propia), fiscal_imprimir_factura_path(@propia), fiscal_cai_path,
      fiscal_anular_factura_path(@propia) ].each do |ruta|
      get ruta
      assert_response :forbidden, ruta
    end
  end

  test "supervisor de Tienda Centro no ve facturas de Tienda Norte" do
    con_tenant(@empresa) do
      CaiRango.create!(caja: cajas(:caja_norte), cai: "9AB12C-3D4E5F-6A7B8C-9D0E1F-2A3B4C-5D", tipo_documento: "01",
                       rango_inicial: 1, rango_final: 100, fecha_limite: Date.current + 100)
    end
    norte = emitir!(con_tenant(@empresa) { SesionCaja.create!(caja: cajas(:caja_norte), usuario: usuarios(:admin)) }, usuarios(:admin))

    iniciar_sesion(usuarios(:supervisor))
    get fiscal_facturas_path
    refute_includes numeros_en_tabla, norte.numero
    get fiscal_factura_path(norte)
    assert_response :forbidden
    post fiscal_anulaciones_path(norte), params: { motivo: "x" }
    assert_response :forbidden
    con_tenant(@empresa) { assert_predicate norte.reload, :emitida? }
  end

  test "una factura de otra empresa no existe" do
    iniciar_sesion(usuarios(:admin))
    get fiscal_factura_path(@otra_empresa)
    assert_response :not_found
    get fiscal_imprimir_factura_path(@otra_empresa)
    assert_response :not_found
  end

  test "detalle: items, pagos y acciones según el rol" do
    con_tenant(@empresa) { @propia.pagos.create!(forma: :efectivo, monto_centavos: 2_150, efectivo_recibido_centavos: 5_000, vuelto_centavos: 2_850) }
    iniciar_sesion(usuarios(:supervisor))
    get fiscal_factura_path(@propia)
    assert_response :success
    assert_select "#items-factura", text: /Arroz Progreso 1 lb/
    assert_select "#pagos-factura", text: /vuelto L 28.50/
    assert_select "#anular-factura"
    assert_select "a[href=?]", fiscal_nueva_nota_credito_path(@propia)
    assert_select "a[href=?]", fiscal_imprimir_factura_path(@propia)
  end

  test "anular: supervisor con motivo; la factura queda ANULADA y el stock vuelve" do
    iniciar_sesion(usuarios(:supervisor))
    get fiscal_anular_factura_path(@propia)
    assert_response :success

    post fiscal_anulaciones_path(@propia), params: { motivo: "" }
    assert_response :unprocessable_entity
    assert_select "#alert", text: /motivo/

    post fiscal_anulaciones_path(@propia), params: { motivo: "Precio equivocado" }
    assert_redirected_to fiscal_factura_path(@propia)
    follow_redirect!
    assert_select "#estado-factura", text: /ANULADA.*Precio equivocado/m
    con_tenant(@empresa) do
      assert_predicate @propia.reload, :anulada?
      assert_equal 1_000, Existencia.find_by(bodega: bodegas(:centro), producto: productos(:arroz)).cantidad_milesimas
    end

    get fiscal_anular_factura_path(@propia)
    assert_response :forbidden, "una anulada ya no se anula"
  end

  test "anular: el cajero no puede" do
    iniciar_sesion(usuarios(:cajero))
    get fiscal_anular_factura_path(@propia)
    assert_response :forbidden
    post fiscal_anulaciones_path(@propia), params: { motivo: "x" }
    assert_response :forbidden
    con_tenant(@empresa) { assert_predicate @propia.reload, :emitida? }
  end

  test "salud del CAI: avisos y bloqueos de las cajas de la tienda" do
    iniciar_sesion(usuarios(:admin))
    get fiscal_cai_path
    assert_response :success
    assert_select "#avisos-cai", text: /Caja 2 \(000-002-01\) vence en 12 días/
    assert_select "#avisos-cai", text: /No se puede emitir la factura en Caja Norte \(001-001-01\): su CAI venció/
    assert_select "#salud-cai tbody tr", count: 6 # 3 cajas × (01, 06)
    assert_respuesta_aislada(cai_rangos(:caja_segunda_factura).cai, cajas(:caja_segunda).nombre)

    cerrar_sesion
    iniciar_sesion(usuarios(:supervisor))
    get fiscal_cai_path
    assert_select "#salud-cai tbody tr", count: 4 # solo Tienda Centro
    assert_select "#avisos-cai", text: /Caja Norte/, count: 0

    cerrar_sesion
    iniciar_sesion(usuarios(:cajero))
    get fiscal_cai_path
    assert_response :forbidden
  end

  test "menú fiscal: facturas, notas de crédito y CAI para admin y supervisor" do
    iniciar_sesion(usuarios(:supervisor))
    get fiscal_root_path
    assert_select "nav a[href=?]", fiscal_facturas_path
    assert_select "nav a[href=?]", fiscal_notas_credito_path
    assert_select "nav a[href=?]", fiscal_cai_path
  end
end
