require "test_helper"

# Art. 53: DOCUMENTO_REFERENCIA de una nota de crédito. docs/CONTRATOS.md: factura_referencia_id es NULL si la nota
# referencia un documento fuera del sistema y la referencia queda en `documento` (reference.correlative de invoicehn).
class Reportes::SarReferenciaExternaTest < ActionDispatch::IntegrationTest
  FECHA = Date.new(2026, 12, 5)

  setup do
    @empresa = empresas(:principal)
    @factura = crear_documento!(sesion: sesiones_caja(:abierta),
                                lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1000 } ],
                                creada_at: Time.utc(2026, 12, 3, 18))
    cliente = con_tenant(@empresa) { Cliente.create!(nombre: "Cliente RTN", rtn: "08019005123456") }
    @nota = crear_documento!(sesion: sesiones_caja(:abierta), tipo: :nota_credito, referencia: @factura, cliente: cliente,
                             lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1000 } ],
                             creada_at: Time.utc(2026, 12, 4, 18))
  end

  test "el Art. 53 informa la referencia de una nota de crédito aunque la factura no esté en el sistema" do
    Factura.unscoped.where(id: @nota.id).update_all(factura_referencia_id: nil) # sin_tenant: prueba
    assert_equal @factura.numero, @nota.reload.documento.dig("reference", "correlative")

    iniciar_sesion(usuarios(:admin))
    get reportes_sar_documentos_path(fecha: FECHA.iso8601, format: :txt)

    assert_response :success
    assert_equal @factura.numero, referencia_de(@nota)
    assert_equal "", referencia_de(@factura) # una factura no referencia nada
  end

  test "con la factura en el sistema sigue saliendo su número" do
    iniciar_sesion(usuarios(:admin))
    get reportes_sar_documentos_path(fecha: FECHA.iso8601, format: :txt)

    assert_equal @factura.numero, referencia_de(@nota)
  end

  private
    def referencia_de(documento)
      linea = response.body.split("\r\n").find { |l| l.split("|", -1)[2] == documento.numero }
      assert linea, "#{documento.numero} no está en el archivo"
      linea.split("|", -1).last
    end
end
