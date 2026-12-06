require "test_helper"

# Las revisiones de bin/qa: qa:criterios (Qa::Criterios) y qa:tenant (Qa::EscapesTenant).
class QaTest < ActiveSupport::TestCase
  PLAN = <<~MD.freeze
    | Área | Qué se prueba | Criterio de aprobación |
    |---|---|---|
    | Caja | Cierre | Cuadra |
    | Respaldo | Restaurar | Abre |
  MD

  def con_proyecto(filas, archivos = {})
    Dir.mktmpdir do |raiz|
      FileUtils.mkdir_p(File.join(raiz, "docs"))
      File.write(File.join(raiz, "docs/PLAN.md"), PLAN)
      FileUtils.mkdir_p(File.join(raiz, "test"))
      File.write(File.join(raiz, "test/criterios.yml"), filas.to_yaml)
      archivos.each do |ruta, contenido|
        FileUtils.mkdir_p(File.dirname(File.join(raiz, ruta)))
        File.write(File.join(raiz, ruta), contenido)
      end
      yield raiz
    end
  end

  def fila(criterio, prueba:, estado: "cumplido", dueño: "fundacion", **extra)
    { "criterio" => criterio, "prueba" => prueba, "dueño" => dueño, "estado" => estado, **extra.transform_keys(&:to_s) }
  end

  CAJA = "Caja: Cierre → Cuadra".freeze
  RESPALDO = "Respaldo: Restaurar → Abre".freeze

  test "qa:criterios pasa con el proyecto real" do
    assert_empty Qa::Criterios.new(Rails.root).errores
  end

  test "qa:criterios pasa con filas completas" do
    filas = [ fila(CAJA, prueba: "test/integration/caja_test.rb"),
              fila(RESPALDO, prueba: "test/jobs/respaldo_test.rb", etiqueta: "respaldo") ]
    archivos = { "test/integration/caja_test.rb" => "test 'x' do end",
                 "test/jobs/respaldo_test.rb" => "test 'x' do\n  solo_qa_final! :respaldo\nend" }
    con_proyecto(filas, archivos) { |raiz| assert_empty Qa::Criterios.new(raiz).errores }
  end

  test "qa:criterios: cumplido exige un archivo test/..._test.rb que exista" do
    filas = [ fila(CAJA, prueba: "test/integration"), fila(RESPALDO, prueba: "test/jobs/no_existe_test.rb") ]
    con_proyecto(filas, "test/integration/caja_test.rb" => "") do |raiz|
      errores = Qa::Criterios.new(raiz).errores
      assert_includes errores, "#{CAJA}: la prueba debe ser un archivo test/..._test.rb (es test/integration)"
      assert_includes errores, "#{RESPALDO}: cumplido, pero no existe el archivo test/jobs/no_existe_test.rb"
    end

    con_proyecto([ fila(CAJA, prueba: "test/notas.txt"), fila(RESPALDO, prueba: "test/x_test.rb", estado: "pendiente") ],
                 "test/notas.txt" => "") do |raiz|
      assert_equal [ "#{CAJA}: la prueba debe ser un archivo test/..._test.rb (es test/notas.txt)" ],
                   Qa::Criterios.new(raiz).errores, "un pendiente no necesita su archivo todavía"
    end
  end

  test "qa:criterios rechaza filas repetidas" do
    filas = [ fila(CAJA, prueba: "test/a_test.rb", estado: "pendiente"), fila(CAJA, prueba: "test/b_test.rb", estado: "pendiente"),
              fila(RESPALDO, prueba: "test/c_test.rb", estado: "pendiente") ]
    con_proyecto(filas) do |raiz|
      assert_equal [ "Fila repetida 2 veces en test/criterios.yml: #{CAJA}" ], Qa::Criterios.new(raiz).errores
    end
  end

  test "qa:criterios: un cumplido con etiqueta llama solo_qa_final! con esa etiqueta" do
    filas = [ fila(CAJA, prueba: "test/caja_test.rb", estado: "pendiente"),
              fila(RESPALDO, prueba: "test/respaldo_test.rb", etiqueta: "respaldo") ]
    [ "test 'x' do end", "solo_qa_final! :concurrencia", "# solo_qa_final! :respaldos" ].each do |contenido|
      con_proyecto(filas, "test/respaldo_test.rb" => contenido) do |raiz|
        assert_equal [ "#{RESPALDO}: test/respaldo_test.rb no llama solo_qa_final! :respaldo (etiqueta respaldo)" ],
                     Qa::Criterios.new(raiz).errores, contenido
      end
    end
    con_proyecto(filas, "test/respaldo_test.rb" => "solo_qa_final!(:respaldo)") do |raiz|
      assert_empty Qa::Criterios.new(raiz).errores
    end
  end

  test "qa:criterios informa filas que faltan o sobran y valores inválidos" do
    filas = [ fila(CAJA, prueba: "", estado: "listo", dueño: "nadie", etiqueta: "lenta"), fila("Otra → cosa", prueba: "test/x_test.rb", estado: "pendiente") ]
    con_proyecto(filas) do |raiz|
      errores = Qa::Criterios.new(raiz).errores
      assert_includes errores, "Falta en test/criterios.yml: #{RESPALDO}"
      assert_includes errores, "No está en docs/PLAN.md: Otra → cosa"
      assert_includes errores, "#{CAJA}: dueño inválido (\"nadie\")"
      assert_includes errores, "#{CAJA}: estado inválido (\"listo\")"
      assert_includes errores, "#{CAJA}: etiqueta inválida (\"lenta\")"
      assert_includes errores, "#{CAJA}: falta la ruta de la prueba"
    end
  end

  # QA (riesgo): unscoped y rewhere(empresa_id:) ven otra empresa aun con tenant fijado; bin/qa no los vigilaba.
  test "acts_as_tenant no bloquea unscoped ni rewhere (por eso existe qa:tenant)" do
    con_tenant(empresas(:principal)) do
      assert Producto.unscoped.where(id: productos(:clavos).id).exists?
      assert Producto.rewhere(empresa_id: empresas(:secundaria).id).exists?
    end
  end

  test "qa:tenant pasa con app/ real: toda salida del tenant está anotada" do
    assert_empty Qa::EscapesTenant.revisar(Rails.root.join("app"))
  end

  test "qa:tenant encuentra salidas sin anotar y acepta las anotadas" do
    Dir.mktmpdir do |raiz|
      app = File.join(raiz, "app")
      FileUtils.mkdir_p(File.join(app, "models"))
      File.write(File.join(app, "models/x.rb"), <<~RUBY)
        # Producto.unscoped en un comentario no cuenta
        Producto.unscoped.count
        Producto.rewhere(empresa_id: 2)
        Producto.rewhere("empresa_id" => 2)
        Producto.unscope(where: :empresa_id)
        Producto.unscope(:where)
        ActsAsTenant.without_tenant { Producto.count }
        Producto.unscoped.count # sin_tenant: consola plataforma
        Producto.unscoped.count # sin_tenant:
        ActsAsTenant.with_tenant(empresa) { Producto.count }
      RUBY
      File.write(File.join(app, "models/y.html.erb"), "<%= Producto.unscoped.count %>\n<%# Producto.unscoped %>\n")

      assert_equal [ "app/models/x.rb:2: Producto.unscoped.count",
                     "app/models/x.rb:3: Producto.rewhere(empresa_id: 2)",
                     "app/models/x.rb:4: Producto.rewhere(\"empresa_id\" => 2)",
                     "app/models/x.rb:5: Producto.unscope(where: :empresa_id)",
                     "app/models/x.rb:6: Producto.unscope(:where)",
                     "app/models/x.rb:7: ActsAsTenant.without_tenant { Producto.count }",
                     "app/models/x.rb:9: Producto.unscoped.count # sin_tenant:",
                     "app/models/y.html.erb:1: <%= Producto.unscoped.count %>" ],
                   Qa::EscapesTenant.revisar(app)
    end
  end
end
