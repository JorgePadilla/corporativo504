require "test_helper"

# solo_qa_final!: qué corre en bin/qa, en bin/qa --final y en CI (bin/qa --final con QA_SIN_RENDIMIENTO=1).
class QaFinalHelperTest < ActiveSupport::TestCase
  def con_entorno(variables)
    antes = variables.keys.index_with { |clave| ENV[clave] }
    variables.each { |clave, valor| ENV[clave] = valor }
    yield
  ensure
    antes.each { |clave, valor| ENV[clave] = valor }
  end

  def corre?(etiqueta)
    solo_qa_final!(etiqueta)
    true
  rescue Minitest::Skip
    false
  end

  test "bin/qa: ninguna etiqueta corre" do
    con_entorno("QA_FINAL" => nil, "QA_SIN_RENDIMIENTO" => nil) do
      QaFinalHelper::ETIQUETAS.each { |etiqueta| refute corre?(etiqueta), etiqueta }
    end
  end

  test "bin/qa --final: todas corren" do
    con_entorno("QA_FINAL" => "1", "QA_SIN_RENDIMIENTO" => nil, "CI" => "true") do # bin/ci siempre fija CI
      QaFinalHelper::ETIQUETAS.each { |etiqueta| assert corre?(etiqueta), etiqueta }
    end
  end

  test "CI (bin/qa --final con QA_SIN_RENDIMIENTO=1): concurrencia y respaldo corren; rendimiento no" do
    con_entorno("QA_FINAL" => "1", "QA_SIN_RENDIMIENTO" => "1") do
      assert corre?(:concurrencia)
      assert corre?(:respaldo)
      refute corre?(:rendimiento)
    end
  end

  test "una etiqueta desconocida falla" do
    assert_raises(ArgumentError) { solo_qa_final!(:lenta) }
  end
end
