require "test_helper"
require "rake"

# Cuenta de prueba de la clínica dental en producción (bin/rails demo:clinica) y el seed que comparte la clase.
class Demo::ClinicaDentalTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  EMAIL = "odontologo@miclinica.test"

  def cuenta(email: EMAIL, clave: "clave-demo-123") =
    Demo::ClinicaDental.cuenta_de_prueba!(email: email, nombre: "Odontólogo Demo", clave: clave)

  def ejecutar_tarea(entrada, email: EMAIL)
    Rails.application.load_tasks unless Rake::Task.task_defined?("demo:clinica")
    tarea = Rake::Task["demo:clinica"]
    tarea.reenable
    stdin = $stdin
    $stdin = StringIO.new(entrada)
    ENV["EMAIL"] = email
    capture_io { tarea.invoke }
  ensure
    $stdin = stdin
    ENV.delete("EMAIL")
  end

  test "crea la clínica en plan Total con un solo admin, CAI de demostración y las ventas de muestra" do
    assert_no_enqueued_emails do
      empresa = cuenta
      usuario = Usuario.find_by!(email: EMAIL)

      assert usuario.authenticate("clave-demo-123")
      refute usuario.pendiente_de_invitacion?
      refute usuario.plataforma?
      assert_equal [ [ empresa.id, "admin" ] ], usuario.membresias.pluck(:empresa_id, :rol)
      assert_equal [ "Clínica Dental (demo)", "00000000000504" ], [ empresa.razon_social, empresa.rtn ]
      assert empresa.emisor_completo?

      con_tenant(empresa) do
        assert_equal [ usuario.id ], empresa.membresias.pluck(:usuario_id)
        tienda = Tienda.sole
        assert_equal "total", tienda.plan
        assert tienda.modulos.values_at("inventario", "reportes").all?
        assert_equal [ "DEMO-SIN-VALOR-FISCAL" ], CaiRango.distinct.pluck(:cai)
        assert_equal %w[factura nota_credito], CaiRango.order(:tipo_documento).pluck(:tipo_documento)
        assert_equal [ 6, 1, 1 ], [ Factura.count, Compra.count, OrdenConsumo.count ]
        assert_equal [ usuario.id ], Factura.distinct.pluck(:usuario_id)
        servicios = Producto.where(servicio: true)
        assert_equal 4, servicios.count
        assert servicios.all? { |s| RecetaItem.where(producto: s).exists? }
      end
    end
  end

  test "correrla otra vez cambia la contraseña y no duplica nada" do
    empresa = cuenta
    cuenta(clave: "otra-clave-456")

    assert Usuario.find_by!(email: EMAIL).authenticate("otra-clave-456")
    assert_equal 1, Empresa.where(rtn: Demo::ClinicaDental::RTN_PRUEBA).count
    con_tenant(empresa) { assert_equal [ 6, 1, 1, 1 ], [ Factura.count, Compra.count, Tienda.count, empresa.membresias.count ] }
  end

  test "no toma el correo de alguien de otra empresa ni de un usuario plataforma" do
    [ usuarios(:admin), usuarios(:plataforma) ].each do |ocupado|
      assert_raises(Demo::ClinicaDental::CorreoOcupado) { cuenta(email: ocupado.email) }
    end
    refute Empresa.exists?(rtn: Demo::ClinicaDental::RTN_PRUEBA)
  end

  test "una contraseña corta no deja nada a medias" do
    assert_raises(ActiveRecord::RecordInvalid) { cuenta(clave: "corta") }
    refute Usuario.exists?(email: EMAIL)
    refute Empresa.exists?(rtn: Demo::ClinicaDental::RTN_PRUEBA)
  end

  test "la tarea pide la contraseña dos veces y no la imprime" do
    salida, = ejecutar_tarea("clave-demo-123\nclave-demo-123\n")

    assert_match "Clínica Dental (demo)", salida
    refute_match "clave-demo-123", salida
    assert Usuario.find_by!(email: EMAIL).authenticate("clave-demo-123")
  end

  test "la tarea aborta si las contraseñas no coinciden" do
    assert_raises(SystemExit) { ejecutar_tarea("clave-demo-123\notra-cosa-99\n") }
    refute Usuario.exists?(email: EMAIL)
  end

  test "el seed sigue dejando sus tres usuarios y su CAI con forma del SAR" do
    capture_io { load Rails.root.join("db/seeds/clinica_dental.rb") }
    empresa = Empresa.find_by!(rtn: "08019024000017")
    con_tenant(empresa) do
      assert_equal %w[admin bodeguero cajero], empresa.membresias.order(:rol).pluck(:rol)
      assert CaiRango.pluck(:cai).all? { |cai| cai.match?(/\A[0-9A-F]{6}(-[0-9A-F]{6}){4}-[0-9A-F]{2}\z/) }
      assert_equal [ usuarios_de(empresa, "cajero") ], Factura.distinct.pluck(:usuario_id)
    end
  end

  private
    def usuarios_de(empresa, rol) = Membresia.find_by!(empresa: empresa, rol: rol).usuario_id
end
