require "test_helper"

# Facturacion::SaludCai: el aviso de pos (por vencer: < 30 días o < 500 disponibles) y el bloqueo (vencido o agotado),
# con la misma decisión que la emisión.
class FiscalSaludCaiTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
  end

  def salud(caja, tipo = :factura, en: Date.current) = Facturacion::SaludCai.new(caja: caja, tipo: tipo, en: en)

  def serie!(caja, ultimo, tipo = "01")
    con_tenant(@empresa) do
      SerieDocumento.find_or_create_by!(caja: caja, tipo_documento: tipo).update!(ultimo_numero: ultimo)
    end
  end

  test "vigente: sin aviso, con lo disponible y los días" do
    s = salud(cajas(:caja1))
    assert_equal :vigente, s.estado
    refute s.avisa?
    refute s.bloquea?
    assert_nil s.mensaje
    assert_equal cai_rangos(:caja1_factura), s.cai_rango
    assert_equal 5_000, s.disponibles
    assert_equal 200, s.dias_restantes
    assert_equal 1, s.siguiente_numero
  end

  test "por vencer: menos de 30 días y menos de 500 números" do
    s = salud(cajas(:caja2)) # CAI 1..300, vence en 12 días
    assert_equal :por_vencer, s.estado
    assert s.avisa?
    refute s.bloquea?
    assert_equal "El CAI de facturas de Caja 2 (000-002-01) vence en 12 días y quedan 300 números. Solicite el siguiente al SAR.",
                 s.mensaje
  end

  test "por vencer solo por números (< 500 disponibles)" do
    serie!(cajas(:caja1), 4_600)
    s = salud(cajas(:caja1))
    assert_equal :por_vencer, s.estado
    assert_equal 400, s.disponibles
    assert_match "quedan 400 números", s.mensaje
    refute_match "vence", s.mensaje
  end

  test "un CAI nuevo registrado con anticipación quita el aviso" do
    con_tenant(@empresa) do
      CaiRango.create!(caja: cajas(:caja2), cai: "8BF61B-7A9E36-4B2C8D-5F0A7B-6C3D9E-2F", tipo_documento: "01",
                       rango_inicial: 301, rango_final: 5_000, fecha_limite: Date.current + 300)
    end
    s = salud(cajas(:caja2))
    assert_equal :vigente, s.estado
    assert_equal 5_000, s.disponibles
    assert_equal 300, s.dias_restantes
    assert_equal cai_rangos(:caja2_factura), s.cai_rango, "se sigue usando el rango que cubre el siguiente número"
  end

  test "vencido bloquea con el mismo mensaje de la emisión" do
    s = salud(cajas(:caja_norte))
    assert_equal :vencido, s.estado
    assert s.bloquea?
    sesion = con_tenant(@empresa) { SesionCaja.create!(caja: cajas(:caja_norte), usuario: usuarios(:supervisor)) }
    error = assert_raises(Facturacion::Error) do
      Facturacion::Emision.new(sesion_caja: sesion, usuario: usuarios(:supervisor))
                          .emitir!(tipo: :factura, lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ])
    end
    assert_equal s.mensaje, error.message
  end

  test "agotado bloquea" do
    serie!(cajas(:caja2), 300)
    s = salud(cajas(:caja2))
    assert_equal :agotado, s.estado
    assert s.bloquea?
    assert_equal 0, s.disponibles
    assert_match "el rango de su CAI se agotó", s.mensaje
  end

  test "sin CAI de notas de crédito" do
    s = salud(cajas(:caja2), :nota_credito)
    assert_equal :sin_cai, s.estado
    assert_equal "No se puede emitir la nota de crédito en Caja 2 (000-002-06): no tiene un CAI registrado. " \
                 "El administrador debe registrar el nuevo CAI que otorgue el SAR.", s.mensaje
  end

  test "de_caja: facturas y notas de crédito" do
    assert_equal [ [ :factura, :vigente ], [ :nota_credito, :vigente ] ],
                 Facturacion::SaludCai.de_caja(cajas(:caja1)).map { |s| [ s.tipo, s.estado ] }
  end

  test "el último día todavía es vigente (fecha de Honduras)" do
    s = salud(cajas(:caja1), en: cai_rangos(:caja1_factura).fecha_limite)
    assert_equal :por_vencer, s.estado
    assert_match "vence hoy", s.mensaje
    assert_equal :vencido, salud(cajas(:caja1), en: cai_rangos(:caja1_factura).fecha_limite + 1).estado
  end
end
