require "test_helper"

# Un CAI vigente que empieza después del siguiente número de la caja (p. ej. 501..1000 porque 1..500 se usaron en
# otro sistema) no está agotado: la venta se bloquea (el rango debe cubrir el siguiente número), pero el aviso
# dice lo que pasa.
class FiscalCaiAntesDelRangoTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
    con_tenant(@empresa) do
      cai_rangos(:caja_norte_vencido).update!(activo: false)
      CaiRango.create!(caja: cajas(:caja_norte), cai: "9C072C-8BAF47-5C3D9E-6A1B8C-7D4E0F-3A", tipo_documento: "01",
                       rango_inicial: 501, rango_final: 1_000, fecha_limite: Date.current + 100)
    end
    @sesion = con_tenant(@empresa) { SesionCaja.create!(caja: cajas(:caja_norte), usuario: usuarios(:supervisor)) }
  end

  def emitir! = Facturacion::Emision.new(sesion_caja: @sesion, usuario: usuarios(:supervisor))
                                    .emitir!(lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ])

  test "un CAI nuevo que no empieza en 1 no se reporta como agotado" do
    error = assert_raises(Facturacion::Error) { emitir! }
    assert_no_match "se agotó", error.message, "el rango 501..1000 está intacto"
    assert_equal "No se puede emitir la factura en Caja Norte (001-001-01): el siguiente número (1) está antes del rango " \
                 "de su CAI vigente (501 a 1000). El administrador debe ajustar la numeración de la caja en " \
                 "Administración › Rangos CAI («Ajustar numeración» en el CAI que otorgó el SAR).", error.message
    assert_equal 0, con_tenant(@empresa) { SerieDocumento.ultimo_numero(cajas(:caja_norte), :factura) }

    # La salud del CAI dice lo mismo (no "agotado"), y no es una renovación: no se salta al 501.
    salud = Facturacion::SaludCai.new(caja: cajas(:caja_norte))
    assert_equal :fuera_de_rango, salud.estado
    assert salud.bloquea?
    assert_equal error.message, salud.mensaje
  end

  test "con la serie en el número anterior al rango, la caja factura desde el inicio del CAI" do
    con_tenant(@empresa) { SerieDocumento.create!(caja: cajas(:caja_norte), tipo_documento: :factura, ultimo_numero: 500) }
    assert_equal "001-001-01-00000501", emitir!.numero
  end
end
