require "test_helper"

class Etiquetas::SimboloTest < ActiveSupport::TestCase
  test "QR por defecto y Code 128 si la empresa lo escoge" do
    empresa = empresas(:principal)
    assert empresa.etiqueta_qr?
    qr = Etiquetas::Simbolo.svg(empresa, "LL2055516MI")
    assert qr.html_safe?
    assert qr.start_with?("<svg"), "sin la declaración XML"
    assert_includes qr, "<path"

    empresa.formato_etiqueta = "code128"
    assert_includes Etiquetas::Simbolo.svg(empresa, "LL2055516MI"), "<rect x="
  end

  test "códigos seguros para la pistola: solo letras y números" do
    assert Etiquetas::Simbolo.seguro_para_pistola?("LL2055516MI")
    assert Etiquetas::Simbolo.seguro_para_pistola?("7421000000017")
    refute Etiquetas::Simbolo.seguro_para_pistola?("205/55R16")
    refute Etiquetas::Simbolo.seguro_para_pistola?("FRIJOL-LB")
    refute Etiquetas::Simbolo.seguro_para_pistola?("CAFÉ1")
  end

  test "la empresa solo acepta los formatos y tamaños conocidos" do
    empresa = empresas(:principal)
    empresa.formato_etiqueta = "ean13"
    empresa.tamano_etiqueta = "10x10"
    refute empresa.valid?
    assert empresa.errors.key?(:formato_etiqueta)
    assert empresa.errors.key?(:tamano_etiqueta)
  end
end
