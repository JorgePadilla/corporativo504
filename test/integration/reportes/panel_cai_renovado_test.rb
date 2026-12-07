require "test_helper"

# Avisos de CAI del panel por caja y tipo de documento: si la caja ya tiene registrado un rango sano del mismo tipo,
# el aviso del rango viejo no sale (hacer lo que pide el aviso lo quita).
class Reportes::PanelCaiRenovadoTest < ActionDispatch::IntegrationTest
  setup do
    @empresa = empresas(:principal)
    # Rango 1..5000 de la Caja 1 con 200 números libres.
    con_tenant(@empresa) { SerieDocumento.find_by!(caja: cajas(:caja1), tipo_documento: "01").update!(ultimo_numero: 4_800) }
    iniciar_sesion(usuarios(:admin))
  end

  test "el panel no pide un CAI nuevo si la caja ya tiene el siguiente rango registrado" do
    get root_path
    assert_select "#avisos-cai [role=alert]", text: /CAI de Caja 1 .*le quedan 200 números/m, count: 1

    registrar_rango!("01", 5_001, 20_000, Date.current + 300)
    get root_path

    assert_response :success
    assert_select "#avisos-cai [role=alert]", text: /CAI de Caja 1/, count: 0
    assert_select "#avisos-cai [role=alert]", /CAI de Caja 2/ # caja2_factura sigue por vencer
  end

  test "un rango sano de notas de crédito no apaga el aviso de facturas" do
    registrar_rango!("06", 501, 5_000, Date.current + 300)
    get root_path

    assert_select "#avisos-cai [role=alert]", text: /CAI de Caja 1/, count: 1
  end

  test "si ningún rango del grupo está sano se avisa una vez, con el que más dura" do
    # El rango viejo tiene 200 números; el nuevo dura 300 días pero solo trae 100 números.
    registrar_rango!("01", 5_001, 5_100, Date.current + 300)
    get root_path

    assert_select "#avisos-cai [role=alert]", text: /CAI de Caja 1/, count: 1
    assert_select "#avisos-cai [role=alert]", text: /CAI de Caja 1 .*vence en \d+ días.*le quedan 100 números/m
  end

  test "aislamiento: el rango de otra empresa no se cuenta como reemplazo" do
    con_tenant(empresas(:secundaria)) do
      CaiRango.create!(caja: cajas(:caja_segunda), cai: "BC23DE-45F067-8901BC-DEF023-456789-0B", tipo_documento: "01",
                       rango_inicial: 2_001, rango_final: 9_000, fecha_limite: Date.current + 300)
    end
    get root_path

    assert_select "#avisos-cai [role=alert]", text: /CAI de Caja 1/, count: 1
    assert_respuesta_aislada(cajas(:caja_segunda).nombre)
  end

  private
    def registrar_rango!(tipo, inicial, final, fecha_limite)
      con_tenant(@empresa) do
        CaiRango.create!(caja: cajas(:caja1), cai: "AB12CD-34EF56-7890AB-CDEF12-345678-#{tipo}", tipo_documento: tipo,
                         rango_inicial: inicial, rango_final: final, fecha_limite: fecha_limite)
      end
    end
end
