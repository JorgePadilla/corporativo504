require "test_helper"

# Criterio (docs/PLAN.md): "SAR Art. 42: Un rango CAI vencido con números sin usar → Aparece en el aviso con el rango
# sin usar exacto". También los rangos dados de baja; un rango agotado o vigente no aparece.
class Reportes::SarDocumentosNoUsadosTest < ActionDispatch::IntegrationTest
  setup do
    @empresa = empresas(:principal)
    # caja_norte_vencido: 001-001-01, rango 1 a 1000, venció ayer. Se usaron 3 números (uno anulado: sigue usado).
    sesion_norte = con_tenant(@empresa) { SesionCaja.create!(caja: cajas(:caja_norte), usuario: usuarios(:admin)) }
    3.times do |i|
      crear_documento!(sesion: sesion_norte, lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1000 } ],
                       estado: (i == 2 ? :anulada : :emitida), creada_at: 3.days.ago)
    end

    con_tenant(@empresa) do
      # Dado de baja (aún sin vencer) sin ningún número usado.
      @baja = CaiRango.create!(caja: cajas(:caja2), cai: "8BF61B-7A9E36-4B2C8D-5F0A7B-6C3D9E-2F", tipo_documento: "06",
                               rango_inicial: 101, rango_final: 250, fecha_limite: Date.current + 90, activo: false)
      # Vencido y agotado: no aparece.
      @caja3 = Caja.create!(tienda: tiendas(:centro), bodega: bodegas(:centro), nombre: "Caja 3", punto_emision: "003")
      @agotado = CaiRango.create!(caja: @caja3, cai: "9C072C-8B0F47-5C3D9E-6A1B8C-7D4E0F-3A", tipo_documento: "01",
                                  rango_inicial: 1, rango_final: 2, fecha_limite: Date.current - 3)
      @sesion3 = SesionCaja.create!(caja: @caja3, usuario: usuarios(:admin))
    end
    2.times { crear_documento!(sesion: @sesion3, lineas: [ { producto: productos(:frijol), cantidad_milesimas: 1000 } ]) }

    # Otra empresa con un rango vencido sin usar: no debe aparecer.
    con_tenant(empresas(:secundaria)) do
      @ajeno = CaiRango.create!(caja: cajas(:caja_segunda), cai: "AJENO1-000000-000000-000000-000000-00",
                                tipo_documento: "06", rango_inicial: 1, rango_final: 50, fecha_limite: Date.current - 10)
    end
  end

  test "el rango vencido aparece con el rango sin usar exacto y el dado de baja también" do
    iniciar_sesion(usuarios(:admin))
    get reportes_sar_no_usados_path

    assert_response :success
    assert_select "#documentos-no-usados tbody tr", 2
    assert_select "#documentos-no-usados tbody tr", text: /001-001-01-00000004 al 001-001-01-00001000/ do |fila|
      assert_match cai_rangos(:caja_norte_vencido).cai, fila.text
      assert_match "Vencido el #{(Date.current - 1).strftime("%d/%m/%Y")}", fila.text
      assert_match "997", fila.text
    end
    assert_select "#documentos-no-usados tbody tr", text: /000-002-06-00000101 al 000-002-06-00000250/ do |fila|
      assert_match "Dado de baja", fila.text
      assert_match "150", fila.text
    end
    assert_select "#documentos-no-usados", text: /#{@agotado.cai}/, count: 0
    assert_select "#documentos-no-usados", text: /#{cai_rangos(:caja1_factura).cai}/, count: 0 # vigente
    assert_respuesta_aislada(@ajeno.cai)
  end

  test "el archivo de texto del aviso trae la línea exacta para el SAR" do
    iniciar_sesion(usuarios(:admin))
    get reportes_sar_no_usados_path(format: :txt)

    assert_response :success
    assert_equal "text/plain", response.media_type
    assert_match(/attachment; filename="SAR-Art42-documentos-no-usados-\d{4}-\d{2}-\d{2}\.txt"/, response.headers["Content-Disposition"])
    lineas = response.body.split("\r\n")
    assert_equal Reportes::Sar::DocumentosNoUsados::ENCABEZADO.join("|"), lineas.first
    vencido = cai_rangos(:caja_norte_vencido)
    assert_includes lineas, [ "01", vencido.cai, "001", "001", "001-001-01-00000001", "001-001-01-00001000",
                              (Date.current - 1).strftime("%d/%m/%Y"), "Vencido el #{(Date.current - 1).strftime("%d/%m/%Y")}",
                              "001-001-01-00000004", "001-001-01-00001000", "997" ].join("|")
    assert_includes lineas, [ "06", @baja.cai, "000", "002", "000-002-06-00000101", "000-002-06-00000250",
                              @baja.fecha_limite.strftime("%d/%m/%Y"), "Dado de baja",
                              "000-002-06-00000101", "000-002-06-00000250", "150" ].join("|")
    assert_equal 3, lineas.size
    refute_includes response.body, @ajeno.cai

    get reportes_sar_no_usados_path(format: :xlsx)
    assert_response :success
    assert_equal Mime[:xlsx].to_s, response.media_type
  end

  test "el último número usado sale de los documentos del rango (anulados incluidos)" do
    aviso = con_tenant(@empresa) { Reportes::Sar::DocumentosNoUsados.new(tiendas: Tienda.all).filas }
    fila = aviso.find { |f| f.cai_rango == cai_rangos(:caja_norte_vencido) }

    assert_equal 4, fila.desde
    assert_equal 1000, fila.hasta
    assert_equal 997, fila.cantidad
    refute aviso.any? { |f| f.cai_rango == @agotado }, "un rango agotado no tiene números sin usar"
  end

  test "solo el admin exporta al SAR" do
    %i[supervisor cajero bodeguero].each do |usuario|
      iniciar_sesion(usuarios(usuario))
      [ reportes_sar_root_path, reportes_sar_no_usados_path, reportes_sar_no_usados_path(format: :txt),
        reportes_sar_documentos_path(format: :txt), reportes_sar_resumen_path, reportes_sar_resumen_path(format: :pdf) ].each do |ruta|
        get ruta
        assert_response :forbidden, "#{usuario} no debería entrar a #{ruta}"
      end
      cerrar_sesion
    end
  end
end
