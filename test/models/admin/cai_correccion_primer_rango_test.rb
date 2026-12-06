require "test_helper"

# Corregir el primer CAI de una caja antes de vender (Admin::CaiRangosController#update → registrar_con_serie) vuelve
# a alinear la serie a rango_inicial - 1, también cuando la serie ya estaba en otro valor (QA: antes solo se alineaba
# con la serie en 0 y rango_inicial > 1, y 501..1000 corregido a 1..1000 dejaba 1..500 saltados sin aviso).
class Admin::CaiCorreccionPrimerRangoTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
    @caja = con_tenant(@empresa) do
      Caja.create!(tienda: tiendas(:centro), bodega: bodegas(:centro), nombre: "Caja QA", punto_emision: "009")
    end
    @rango = con_tenant(@empresa) do
      CaiRango.new(empresa: @empresa, caja: @caja, cai: "9C072C-8BAF47-5C3D9E-6A1B8C-7D4E0F-3A", tipo_documento: "factura",
                   rango_inicial: 501, rango_final: 1_000, fecha_limite: Date.current + 30)
    end
    assert con_tenant(@empresa) { @rango.registrar_con_serie }
    assert_equal 500, ultimo
  end

  def ultimo = con_tenant(@empresa) { SerieDocumento.ultimo_numero(@caja, :factura) }

  def corregir!(inicio)
    con_tenant(@empresa) do
      assert Pundit.policy(membresias(:admin), @rango).update?, "sin documentos el admin puede corregir el rango"
      @rango.assign_attributes(rango_inicial: inicio)
      assert @rango.registrar_con_serie, @rango.errors.full_messages.to_sentence
    end
  end

  def emitir!
    sesion = con_tenant(@empresa) { SesionCaja.create!(caja: @caja, usuario: usuarios(:supervisor)) }
    Facturacion::Emision.new(sesion_caja: sesion, usuario: usuarios(:supervisor))
                        .emitir!(lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ])
  end

  test "501..1000 corregido a 1..1000: la primera factura es la 1 y el Art. 42 avisa exactamente 2..1000" do
    corregir!(1)
    assert_equal 0, ultimo
    factura = emitir!
    assert_equal "000-009-01-00000001", factura.numero

    travel_to(Date.current + 31) do
      filas = con_tenant(@empresa) { Reportes::Sar::DocumentosNoUsados.new(tiendas: Tienda.all).filas.select { |f| f.caja == @caja } }
      assert_equal [ "000-009-01-00000002 al 000-009-01-00001000" ], filas.map(&:rango_sin_usar)
    end
  end

  test "501..1000 corregido a 601..1000: la serie queda en 600 y la caja emite" do
    corregir!(601)
    assert_equal 600, ultimo
    salud = Facturacion::SaludCai.new(caja: @caja)
    assert salud.emite?, "#{salud.estado}: #{salud.mensaje}"
    assert_equal "000-009-01-00000601", emitir!.numero
  end

  test "con un segundo rango de la misma caja y tipo, corregir el primero ya no mueve la serie" do
    con_tenant(@empresa) do
      otro = CaiRango.new(empresa: @empresa, caja: @caja, cai: "9C072C-8BAF47-5C3D9E-6A1B8C-7D4E0F-3B",
                          tipo_documento: "factura", rango_inicial: 2_001, rango_final: 3_000, fecha_limite: Date.current + 30)
      assert otro.registrar_con_serie, otro.errors.full_messages.to_sentence
    end
    corregir!(601)
    assert_equal 500, ultimo
  end

  test "otra empresa no ve ni mueve la serie de esta caja" do
    con_tenant(empresas(:secundaria)) do
      assert_not CaiRango.exists?(@rango.id)
      assert_equal 0, SerieDocumento.where(caja_id: @caja.id).count
    end
  end
end
