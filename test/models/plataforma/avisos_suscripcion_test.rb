require "test_helper"

# Avisos de vencimiento a los admins (frente correo-avisos): días exactos, sin duplicar, solo a admins activos con
# contraseña creada de empresas activas, y nunca a suspendidas ni a empresas sin suscripción.
class Plataforma::AvisosSuscripcionTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  HOY = Date.new(2026, 12, 10)

  setup do
    @principal = empresas(:principal) # admins activos: admin y dueno
    @admins = [ usuarios(:admin), usuarios(:dueno) ]
  end

  test "avisa exactamente a los 7, 3, 1 y 0 días y el primer día vencida; no a los 8, 6, 2 ni -2" do
    suscripcion = Suscripcion.create!(empresa: @principal, pagado_hasta: HOY + 30, monto_mensual_centavos: 2_500)

    { 8 => false, 7 => true, 6 => false, 3 => true, 2 => false, 1 => true, 0 => true, -1 => true, -2 => false }.each do |dias, avisa|
      suscripcion.update_columns(pagado_hasta: HOY + dias, ultimo_aviso: nil)
      if avisa
        assert_enqueued_emails(2) { assert_equal 2, avisos.enviar!, "#{dias} días" }
        assert_equal "#{(HOY + dias).iso8601}:#{dias}", suscripcion.reload.ultimo_aviso
      else
        assert_enqueued_emails(0) { assert_equal 0, avisos.enviar!, "#{dias} días" }
        assert_nil suscripcion.reload.ultimo_aviso, "#{dias} días"
      end
    end
  end

  test "por vencer y vencida usan su correo, con los días, a cada admin" do
    suscripcion = Suscripcion.create!(empresa: @principal, pagado_hasta: HOY + 3)
    avisos.enviar!
    @admins.each { |admin| assert_enqueued_email_with SuscripcionesMailer, :por_vencer, args: [ suscripcion, admin, 3 ] }

    suscripcion.update_columns(pagado_hasta: nil, prueba_hasta: HOY - 1)
    avisos.enviar!
    @admins.each { |admin| assert_enqueued_email_with SuscripcionesMailer, :vencida, args: [ suscripcion, admin ] }
  end

  test "correr el job dos veces el mismo día no duplica" do
    suscripcion = Suscripcion.create!(empresa: @principal, pagado_hasta: HOY + 7)

    assert_enqueued_emails(2) { AvisosSuscripcionJob.perform_now(hoy: HOY) }
    assert_enqueued_emails(0) { AvisosSuscripcionJob.perform_now(hoy: HOY) }
    assert_equal "2026-12-17:7", suscripcion.reload.ultimo_aviso
  end

  test "si otra corrida ya guardó la clave, la que llega tarde no repite" do
    suscripcion = Suscripcion.create!(empresa: @principal, pagado_hasta: HOY + 7)
    tardia = avisos
    assert_equal 1, tardia.pendientes.size # leyó antes de que la otra corrida guardara

    avisos.enviar!
    assert_enqueued_emails(0) { assert_equal 0, tardia.enviar! }
    assert_equal "2026-12-17:7", suscripcion.reload.ultimo_aviso
  end

  test "una renovación (otro vencimiento) vuelve a avisar en sus días" do
    suscripcion = Suscripcion.create!(empresa: @principal, pagado_hasta: HOY + 7)
    assert_enqueued_emails(2) { avisos.enviar! }

    suscripcion.update!(pagado_hasta: HOY + 7 + 1.month)
    assert_enqueued_emails(0) { avisos.enviar! }

    nuevo = suscripcion.reload.vence_el
    assert_enqueued_emails(2) { avisos(nuevo - 7).enviar! }
    assert_equal "#{nuevo.iso8601}:7", suscripcion.reload.ultimo_aviso
    assert_enqueued_emails(0) { avisos(nuevo - 6).enviar! }
    assert_enqueued_emails(2) { avisos(nuevo - 3).enviar! }
  end

  test "las suspendidas, las de empresas inactivas y las empresas sin suscripción no reciben avisos" do
    assert_empty avisos.pendientes, "sin suscripciones no hay avisos"

    Suscripcion.create!(empresa: @principal, pagado_hasta: HOY + 7, suspendida_manual: true)
    assert_enqueued_emails(0) { avisos.enviar! }

    inactiva = Empresa.create!(razon_social: "Empresa Inactiva, S. A.", activa: false)
    Suscripcion.create!(empresa: inactiva, pagado_hasta: HOY + 3)
    Membresia.create!(empresa: inactiva, usuario: usuarios(:sin_membresia), rol: "admin")
    assert_enqueued_emails(0) { avisos.enviar! }
    assert_empty avisos.pendientes
  end

  test "solo los admins activos con contraseña creada: no el pendiente, el inactivo, la membresía inactiva ni el cajero" do
    pendiente = Usuario.new(nombre: "Pedro Pendiente", email: "pendiente@principal.test").tap { |u| u.clave_al_azar! && u.save! }
    inactivo = Usuario.create!(nombre: "Inés Inactiva", email: "inactiva@principal.test", password: "clave-segura-1", activo: false)
    sin_membresia_activa = Usuario.create!(nombre: "Mario Membresía", email: "membresia@principal.test", password: "clave-segura-1")
    Membresia.create!(empresa: @principal, usuario: pendiente, rol: "admin")
    Membresia.create!(empresa: @principal, usuario: inactivo, rol: "admin")
    Membresia.create!(empresa: @principal, usuario: sin_membresia_activa, rol: "admin", activa: false)
    assert pendiente.pendiente_de_invitacion?

    Suscripcion.create!(empresa: @principal, pagado_hasta: HOY + 1)
    assert_equal @admins.map(&:id).sort, avisos.pendientes.sole.destinatarios.map(&:id).sort
    assert_enqueued_emails(2) { avisos.enviar! }
    argumentos = enqueued_jobs.map { |job| job["arguments"].to_s }
    [ pendiente, inactivo, sin_membresia_activa, usuarios(:cajero), usuarios(:supervisor) ].each do |usuario|
      assert argumentos.none? { |args| args.include?(usuario.to_gid.to_s) }, "#{usuario.nombre} no recibe"
    end
  end

  test "cada empresa avisa solo a sus admins (aislamiento entre empresas)" do
    admin_segunda = Usuario.create!(nombre: "Sara Segunda", email: "admin@segunda.test", password: "clave-segura-1")
    Membresia.create!(empresa: empresas(:secundaria), usuario: admin_segunda, rol: "admin")
    suscripcion = Suscripcion.create!(empresa: @principal, pagado_hasta: HOY + 3)

    avisos.enviar!
    destinatarios = enqueued_jobs.map { |job| job["arguments"].to_s }
    assert destinatarios.none? { |args| args.include?(admin_segunda.to_gid.to_s) }, "el admin de la otra empresa no recibe"
    assert_equal 2, destinatarios.count { |args| args.include?(suscripcion.to_gid.to_s) }
  end

  test "una empresa sin admins (solo cajeros) no recibe y no guarda la clave: queda para el resumen" do
    secundaria = empresas(:secundaria) # dueno y cajero_segunda son cajeros aquí
    suscripcion = Suscripcion.create!(empresa: secundaria, pagado_hasta: HOY + 7)

    assert_enqueued_emails(0) { assert_equal 0, avisos.enviar! }
    assert_nil suscripcion.reload.ultimo_aviso
    assert Plataforma::Panel.new(hoy: HOY).requieren_atencion.any? { |a| a.tipo == :sin_admin && a.fila.empresa == secundaria }

    admin = Usuario.create!(nombre: "Alba Admin", email: "admin@segunda.test", password: "clave-segura-1")
    Membresia.create!(empresa: secundaria, usuario: admin, rol: "admin")
    assert_enqueued_emails(1) { avisos.enviar! }
    assert_enqueued_email_with SuscripcionesMailer, :por_vencer, args: [ suscripcion, admin, 7 ]
  end

  private
    def avisos(hoy = HOY) = Plataforma::AvisosSuscripcion.new(hoy: hoy)
end
