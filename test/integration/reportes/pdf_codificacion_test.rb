require "test_helper"

# Los PDF de reportes usan la Helvetica integrada de Prawn (WinAnsi / Windows-1252). Un nombre con caracteres fuera
# de ese juego (emoji, vietnamita, CJK) no debe tumbar el PDF: se translitera ("ễ" → "e") o se quita.
class Reportes::PdfCodificacionTest < ActionDispatch::IntegrationTest
  FECHA = Date.new(2026, 12, 5)

  setup do
    @empresa = empresas(:principal)
  end

  test "el PDF del cierre se genera con un cajero cuyo nombre no cabe en WinAnsi" do
    usuarios(:cajero).update_columns(nombre: "Nguyễn Thị Lan")
    crear_documento!(sesion: sesiones_caja(:abierta), lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1000 } ],
                     pagos: [ { forma: :efectivo, monto_centavos: :total } ], creada_at: Time.utc(2026, 12, 5, 18))
    iniciar_sesion(usuarios(:admin))

    get reportes_cierre_path(periodo: "dia", fecha: FECHA.iso8601, format: :pdf)

    assert_response :success
    assert response.body.start_with?("%PDF")
  end

  test "el PDF del cierre se genera con un emoji en el nombre comercial y en la tienda" do
    @empresa.update_columns(nombre_comercial: "Pulpería La Bendición 🙏")
    tiendas(:centro).update_columns(nombre: "Tienda 中央 Centro")
    iniciar_sesion(usuarios(:admin))

    get reportes_cierre_path(periodo: "dia", fecha: FECHA.iso8601, format: :pdf)

    assert_response :success
    assert response.body.start_with?("%PDF")
  end

  test "el PDF de diferencias de caja se genera con un cajero fuera de WinAnsi" do
    usuarios(:cajero).update_columns(nombre: "Nguyễn Thị Lan 👩‍💼")
    con_tenant(@empresa) do
      sesiones_caja(:abierta).update!(cerrada_at: Time.utc(2026, 12, 5, 22), efectivo_esperado_centavos: 50_000,
                                      efectivo_contado_centavos: 49_000, diferencia_centavos: -1_000)
    end
    iniciar_sesion(usuarios(:admin))

    get reportes_diferencias_path(periodo: "dia", fecha: FECHA.iso8601, format: :pdf)

    assert_response :success
  end

  test "el PDF del resumen de ventas del Art. 38 se genera con un emoji en el nombre comercial" do
    @empresa.update_columns(nombre_comercial: "Pulpería La Bendición 🙏")
    crear_documento!(sesion: sesiones_caja(:abierta), lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1000 } ],
                     creada_at: Time.utc(2026, 12, 3, 18))
    iniciar_sesion(usuarios(:admin))

    get reportes_sar_resumen_path(fecha: FECHA.iso8601, format: :pdf)

    assert_response :success
    assert response.body.start_with?("%PDF")
  end

  test "el texto se pasa a WinAnsi sin perder acentos ni el signo menos" do
    winansi = Reportes::Pdf::Documento.method(:winansi)

    assert_equal "Pulpería La Bendición", winansi.("Pulpería La Bendición 🙏")
    assert_equal "Bendición", winansi.("Bendicio\u0301n") # acento combinado (NFD), como lo deja macOS
    assert_equal "Nguyen Thi Lan", winansi.("Nguyễn Thị Lan")
    assert_equal "-L 12.50", winansi.("−L 12.50")
    assert_equal "Tienda ?? Centro", winansi.("Tienda 中央 Centro")
    assert_equal "3", winansi.(3)
  end
end
