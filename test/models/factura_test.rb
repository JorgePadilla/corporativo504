require "test_helper"

# Factura es un documento fiscal: no se borra, no cambia (salvo la anulación) y su tienda es la de su caja.
class FacturaTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
    @sesion = sesiones_caja(:abierta)
  end

  def factura!
    crear_documento!(sesion: @sesion, lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ],
                     pagos: [ { forma: :efectivo, monto_centavos: :total } ])
  end

  def nueva(**atributos)
    Factura.new(tienda: tiendas(:centro), sesion_caja: @sesion, cai_rango: cai_rangos(:caja1_factura),
                numero: "000-001-01-00000099", total_centavos: 1_000, usuario: usuarios(:cajero),
                documento: { "x" => 1 }, **atributos)
  end

  # QA: Factura#destroy borraba el documento y arrastraba pagos e items.
  test "una factura no se borra ni arrastra sus items y pagos" do
    factura = factura!
    con_tenant(@empresa) do
      refute factura.destroy
      assert_includes factura.errors[:base], "Una factura no se borra; se anula"
      assert_raises(ActiveRecord::RecordNotDestroyed) { factura.destroy! }
      assert_raises(ActiveRecord::ReadOnlyRecord) { factura.delete }

      assert Factura.exists?(factura.id)
      assert_equal 1, factura.items.count
      assert_equal 1, factura.pagos.count
    end
  end

  # QA: número y total de una factura emitida se podían cambiar.
  test "una factura emitida no cambia su contenido" do
    factura = factura!
    con_tenant(@empresa) do
      refute factura.update(numero: "000-001-01-00009999", total_centavos: 1)
      assert_match(/no se modifica \(numero, total_centavos\)/, factura.errors[:base].first)
      refute factura.reload.update(cliente_nombre: "OTRO")
      refute factura.reload.update(documento: { "otro" => true })
      assert_equal 1, Factura.where(id: factura.id, numero: factura.numero).count
    end
  end

  test "la anulación solo cambia estado, fecha y motivo; una anulada ya no cambia" do
    factura = factura!
    con_tenant(@empresa) do
      refute factura.update(motivo_anulacion: "Sin anular"), "los campos de anulación solo con estado anulada"
      factura.reload

      assert factura.update(estado: "anulada", anulada_at: Time.current, motivo_anulacion: "Error de digitación")
      assert_predicate factura.reload, :anulada?

      refute factura.update(motivo_anulacion: "Otro motivo")
      refute factura.reload.update(estado: "emitida")
      assert_includes factura.errors[:base], "El documento ya está anulado"
      refute factura.reload.update(estado: "anulada", total_centavos: 0), "anular no permite cambiar otra cosa"
    end
  end

  test "crear_documento! con estado: :anulada sigue funcionando" do
    factura = crear_documento!(sesion: @sesion, lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ],
                               estado: :anulada)
    assert_predicate factura, :anulada?
    assert_equal "Prueba", factura.motivo_anulacion
  end

  # QA (riesgo): una factura con tienda distinta de la de su caja descuadraba cierre y ventas diarias.
  test "la tienda de la factura es la de la caja de su sesión" do
    con_tenant(@empresa) do
      factura = nueva(tienda: tiendas(:norte)) # caja1 es de la Tienda Centro
      refute_predicate factura, :valid?
      assert_includes factura.errors[:tienda], "no es la tienda de la caja de la sesión"

      assert_predicate nueva, :valid?
    end
  end

  test "una factura no acepta sesión ni CAI de otra empresa, con o sin tenant" do
    ajena = sin_tenant do
      nueva(empresa: @empresa, sesion_caja: sesiones_caja(:segunda_abierta), cai_rango: cai_rangos(:caja_segunda_factura))
    end
    con_tenant(@empresa) { refute_predicate ajena, :valid? }
    sin_tenant { refute_predicate ajena, :valid? }
  end

  test "al anular, documento pasa a la forma ANULADA de invoicehn; sin anular no cambia" do
    factura = factura!
    con_tenant(@empresa) do
      anulado = Invoicehn::Invoice.from_h(factura.documento).annul(reason: "Error")
      refute factura.update(documento: anulado.to_h), "documento solo cambia al anular"
      factura.reload
      assert factura.update(estado: "anulada", anulada_at: Time.current, motivo_anulacion: "Error",
                            documento: anulado.to_h)
      assert_equal "anulada", factura.reload.documento["status"]
    end
  end

  test "revertir_emision! quita la factura con sus items y pagos (solo para el store de invoicehn)" do
    factura = factura!
    con_tenant(@empresa) do
      factura.revertir_emision!
      refute Factura.exists?(factura.id)
      assert_equal 0, FacturaItem.where(factura_id: factura.id).count
      assert_equal 0, Pago.where(factura_id: factura.id).count
    end
  end
end
