require "test_helper"

# Los datos de demostración (usuarios con contraseña conocida) nunca entran a producción por accidente.
# En test y desarrollo los carga el paso "Tests: Seeds" de bin/qa (db:seed:replant).
class SeedsTest < ActiveSupport::TestCase
  def cargar_seeds_en(entorno, seed_demo: nil)
    anterior_entorno = Rails.env
    anterior_seed = ENV["SEED_DEMO"]
    Rails.env = entorno
    ENV["SEED_DEMO"] = seed_demo
    capture_io { load Rails.root.join("db/seeds.rb").to_s }.first
  ensure
    Rails.env = anterior_entorno
    ENV["SEED_DEMO"] = anterior_seed
  end

  test "en producción sin SEED_DEMO=1 no carga nada" do
    usuarios = Usuario.count
    empresas = Empresa.count

    [ nil, "", "0", "true" ].each do |valor|
      salida = cargar_seeds_en("production", seed_demo: valor)
      assert_match "en producción los datos de demostración no se cargan", salida
    end

    assert_equal usuarios, Usuario.count
    assert_equal empresas, Empresa.count
    refute Usuario.exists?(email: "admin@demo.test")
  end
end
