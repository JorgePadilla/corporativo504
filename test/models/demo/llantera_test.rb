require "test_helper"
require "rake"

# Cuenta de prueba de la llantera en producción (bin/rails demo:llantera) y el seed que comparte la clase.
class Demo::LlanteraTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  EMAIL = "llantera@demo504.test"

  def cuenta(email: EMAIL, clave: "clave-demo-123") =
    Demo::Llantera.cuenta_de_prueba!(email: email, nombre: "Llantera Demo", clave: clave)

  def ejecutar_tarea(entrada, email: EMAIL)
    Rails.application.load_tasks unless Rake::Task.task_defined?("demo:llantera")
    tarea = Rake::Task["demo:llantera"]
    tarea.reenable
    stdin = $stdin
    $stdin = StringIO.new(entrada)
    ENV["EMAIL"] = email
    capture_io { tarea.invoke }
  ensure
    $stdin = stdin
    ENV.delete("EMAIL")
  end

  test "crea la llantera con dos tiendas en plan Total, un solo admin, CAI de demostración y ventas en las dos" do
    assert_no_enqueued_emails do
      empresa = cuenta
      usuario = Usuario.find_by!(email: EMAIL)

      assert usuario.authenticate("clave-demo-123")
      refute usuario.pendiente_de_invitacion?
      refute usuario.plataforma?
      assert_equal [ [ empresa.id, "admin" ] ], usuario.membresias.pluck(:empresa_id, :rol)
      assert_equal [ "Llantera (demo)", "00000000000505" ], [ empresa.razon_social, empresa.rtn ]
      assert empresa.emisor_completo?
      assert_equal [ "qr", "MURCIELAGO" ], [ empresa.formato_etiqueta, empresa.clave_costo ]

      con_tenant(empresa) do
        assert_equal [ usuario.id ], empresa.membresias.pluck(:usuario_id)
        tiendas = Tienda.order(:establecimiento).to_a
        assert_equal %w[000 001], tiendas.map(&:establecimiento)
        assert tiendas.all? { |t| t.plan == "total" && t.modulo?(:inventario) && t.modulo?(:reportes) }
        refute tiendas.any? { |t| t.modulo?(:demo) }
        assert_equal [ "DEMO-SIN-VALOR-FISCAL" ], CaiRango.distinct.pluck(:cai)
        assert_equal 4, CaiRango.count # 01 y 06 en la caja de cada tienda
        assert_equal [ 5, 3 ], tiendas.map { |t| Factura.where(tienda: t).count }
        assert_equal [ usuario.id ], Factura.distinct.pluck(:usuario_id)
        assert_equal [ 1, 3, 1, 1 ], [ Compra.count, Proveedor.count, CajaChica.count, ConteoInventario.count ]
        assert_equal 4, Producto.where(servicio: true).count
        assert Producto.where(codigo: "SVMONTAJE").sole.then { |s| RecetaItem.where(producto: s).exists? }
        assert_equal %w[nueva usada], Producto.where.not(condicion: nil).distinct.order(:condicion).pluck(:condicion)
      end
    end
  end

  test "correrla otra vez cambia la contraseña y no duplica nada" do
    empresa = cuenta
    cuenta(clave: "otra-clave-456")

    assert Usuario.find_by!(email: EMAIL).authenticate("otra-clave-456")
    assert_equal 1, Empresa.where(rtn: Demo::Llantera::RTN_PRUEBA).count
    con_tenant(empresa) do
      assert_equal [ 8, 1, 2, 2, 1, 1, 1 ],
                   [ Factura.count, Compra.count, Tienda.count, Bodega.count, CajaChica.count, ConteoInventario.count,
                     empresa.membresias.count ]
    end
  end

  test "no toma el correo de alguien de otra empresa ni de un usuario plataforma" do
    [ usuarios(:admin), usuarios(:plataforma) ].each do |ocupado|
      assert_raises(Demo::CuentaDePrueba::CorreoOcupado) { cuenta(email: ocupado.email) }
    end
    refute Empresa.exists?(rtn: Demo::Llantera::RTN_PRUEBA)
  end

  test "el admin de la clínica demo no se vuelve admin de la llantera demo" do
    Demo::ClinicaDental.cuenta_de_prueba!(email: EMAIL, nombre: "Odontólogo Demo", clave: "clave-demo-123")

    assert_raises(Demo::CuentaDePrueba::CorreoOcupado) { cuenta }
    refute Empresa.exists?(rtn: Demo::Llantera::RTN_PRUEBA)
  end

  test "una contraseña corta no deja nada a medias" do
    assert_raises(ActiveRecord::RecordInvalid) { cuenta(clave: "corta") }
    refute Usuario.exists?(email: EMAIL)
    refute Empresa.exists?(rtn: Demo::Llantera::RTN_PRUEBA)
  end

  test "la tarea pide la contraseña dos veces y no la imprime" do
    salida, = ejecutar_tarea("clave-demo-123\nclave-demo-123\n")

    assert_match "Llantera (demo)", salida
    refute_match "clave-demo-123", salida
    assert Usuario.find_by!(email: EMAIL).authenticate("clave-demo-123")
  end

  test "la tarea aborta si las contraseñas no coinciden" do
    assert_raises(SystemExit) { ejecutar_tarea("clave-demo-123\notra-cosa-99\n") }
    refute Usuario.exists?(email: EMAIL)
  end

  test "el seed sigue dejando sus tres usuarios, sus nombres de bodega y caja y su CAI con forma del SAR" do
    2.times { capture_io { load Rails.root.join("db/seeds/llantera.rb") } }
    empresa = Empresa.find_by!(rtn: "05019026000031")
    con_tenant(empresa) do
      assert_equal %w[admin bodeguero cajero], empresa.membresias.order(:rol).pluck(:rol)
      assert_equal [ "Bodega de llantas", "Bodega La Lima" ], Bodega.order(:id).pluck(:nombre)
      assert_equal [ "Mostrador", "Mostrador La Lima" ], Caja.order(:id).pluck(:nombre)
      assert CaiRango.pluck(:cai).all? { |cai| cai.match?(/\A[0-9A-F]{6}(-[0-9A-F]{6}){4}-[0-9A-F]{2}\z/) }
      assert_equal 4, CaiRango.count
      tiendas = Tienda.order(:establecimiento).to_a
      assert_equal [ [ usuarios_de(empresa, "cajero") ], [ usuarios_de(empresa, "admin") ] ],
                   tiendas.map { |t| Factura.where(tienda: t).distinct.pluck(:usuario_id) }
      assert_equal [ 5, 3 ], tiendas.map { |t| Factura.where(tienda: t).count }
    end
  end

  private
    def usuarios_de(empresa, rol) = Membresia.find_by!(empresa: empresa, rol: rol).usuario_id
end
