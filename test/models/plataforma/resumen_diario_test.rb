require "test_helper"

# Resumen diario de la plataforma (frente correo-avisos): requieren atención (del panel), lo cobrado ayer sin mezclar
# monedas y los correos que no salieron. Solo se manda si hay algo que reportar.
class Plataforma::ResumenDiarioTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  HOY = Date.new(2026, 12, 10)

  test "vacío: todas las empresas al día, con admin y sin saldo; el job no manda nada" do
    dejar_todo_al_dia!
    resumen = resumen()

    assert resumen.vacio?, resumen.requieren_atencion.keys.inspect
    assert_emails(0) { ResumenPlataformaJob.perform_now(hoy: HOY) }
  end

  test "requieren atención por grupo: por vencer, vencidas, sin suscripción, saldo de implementación y sin admin" do
    Suscripcion.create!(empresa: empresas(:principal), pagado_hasta: HOY + 2, implementacion_centavos: 500_000)
    vencida = Empresa.create!(razon_social: "Empresa Vencida, S. A.")
    Suscripcion.create!(empresa: vencida, prueba_hasta: HOY - 3)
    resumen = resumen()

    refute resumen.vacio?
    grupos = resumen.requieren_atencion
    assert_equal %i[por_vencer vencidas sin_suscripcion saldo_implementacion sin_admin], grupos.keys
    assert_equal [ empresas(:principal) ], grupos[:por_vencer].map { |a| a.fila.empresa }
    assert_equal [ vencida ], grupos[:vencidas].map { |a| a.fila.empresa }
    assert_equal [ empresas(:secundaria) ], grupos[:sin_suscripcion].map { |a| a.fila.empresa }
    assert_includes grupos[:sin_admin].map { |a| a.fila.empresa }, vencida

    assert_equal "Pulpería La Principal: vence el 12 de diciembre de 2026 (en 2 días)", resumen.detalle(:por_vencer, grupos[:por_vencer].sole)
    assert_equal "Empresa Vencida, S. A.: venció el 07 de diciembre de 2026 (hace 3 días)", resumen.detalle(:vencidas, grupos[:vencidas].sole)
    assert_equal "Pulpería La Principal: saldo de L 5,000.00", resumen.detalle(:saldo_implementacion, grupos[:saldo_implementacion].sole)
  end

  test "una empresa cuyo único admin tiene la invitación pendiente: el aviso no sale y el resumen lo dice" do
    dejar_todo_al_dia!
    pendiente = Usuario.new(nombre: "Pedro Pendiente", email: "pendiente@nueva.test").tap { |u| u.clave_al_azar! && u.save! }
    nueva = Empresa.create!(razon_social: "Empresa Nueva, S. A.")
    Membresia.create!(empresa: nueva, usuario: pendiente, rol: "admin")
    Suscripcion.create!(empresa: nueva, prueba_hasta: HOY + 3)

    assert_enqueued_emails(0) { Plataforma::AvisosSuscripcion.new(hoy: HOY).enviar! }
    resumen = resumen()
    refute resumen.requieren_atencion.key?(:sin_admin), "el panel cuenta al admin pendiente como admin"
    assert_equal [ nueva ], resumen.avisos_sin_destinatario.map { |a| a.suscripcion.empresa }

    texto = PlataformaMailer.resumen_diario(usuarios(:plataforma), resumen).text_part.body.decoded
    assert_includes texto, "AVISOS DE VENCIMIENTO QUE NO SALIERON HOY (1)"
    assert_includes texto, "- Empresa Nueva, S. A.: vence el 13 de diciembre de 2026 (en 3 días)"
  end

  test "lo cobrado ayer, suscripciones en USD e implementaciones en lempiras, sin mezclarlas" do
    dejar_todo_al_dia!
    suscripcion = Suscripcion.find_by!(empresa: empresas(:principal))
    suscripcion.update!(implementacion_centavos: 600_000)
    pago(PagoSuscripcion, suscripcion, HOY - 1, 2_500, meses: 1)
    pago(PagoSuscripcion, suscripcion, HOY, 9_900, meses: 1)       # hoy: mañana sale
    pago(PagoSuscripcion, suscripcion, HOY - 2, 7_700, meses: 1)   # antier: ya salió
    pago(PagoImplementacion, suscripcion, HOY - 1, 300_000)
    pago(PagoImplementacion, suscripcion, HOY - 1, 300_000)
    resumen = resumen()

    refute resumen.vacio?, "un cobro de ayer basta para mandar el resumen"
    assert_equal [ 2_500, 600_000 ], resumen.cobrado_ayer.to_h.values_at(:suscripciones_centavos, :implementaciones_centavos)

    texto = PlataformaMailer.resumen_diario(usuarios(:plataforma), resumen).text_part.body.decoded
    assert_includes texto, "COBRADO AYER (09 de diciembre de 2026)"
    assert_includes texto, "Suscripciones: US$ 25.00"
    assert_includes texto, "Implementaciones: L 6,000.00"
    assert_no_match(/US\$ 6,0|L 25\.00|99\.00|77\.00/, texto)
  end

  test "los correos que no salieron: mailer#acción y destinatario, con el conteo" do
    dejar_todo_al_dia!
    resumen = resumen()
    fallas = [
      [ serializado("SuscripcionesMailer", "por_vencer", Suscripcion.first, usuarios(:admin), 3), 2.hours.ago ],
      [ serializado("PasswordsMailer", "reset", usuarios(:cajero)), 1.hour.ago ]
    ]
    resumen.define_singleton_method(:ejecuciones_fallidas) { fallas }

    refute resumen.vacio?, "un correo fallido basta para mandar el resumen"
    assert_equal [ [ "SuscripcionesMailer#por_vencer", "admin@principal.test" ], [ "PasswordsMailer#reset", "cajero@principal.test" ] ],
                 resumen.correos_fallidos.map { |c| [ c.nombre, c.destinatario ] }

    correo = PlataformaMailer.resumen_diario(usuarios(:plataforma), resumen)
    [ correo.html_part.body.decoded, correo.text_part.body.decoded ].each do |cuerpo|
      assert_match(/últimas 24 horas \(2\)/i, cuerpo)
      assert_includes cuerpo, "SuscripcionesMailer#por_vencer a admin@principal.test"
      assert_includes cuerpo, "PasswordsMailer#reset a cajero@principal.test"
      assert_includes cuerpo, "/plataforma"
    end
  end

  test "argumentos con otro formato: solo el conteo y la hora, sin reventar" do
    hora = 3.hours.ago
    raros = [ nil, "texto", {}, { "arguments" => "no es arreglo" }, { "arguments" => [ 1, 2, { "args" => [ { "_aj_globalid" => "gid://x/Producto/1" } ] } ] },
              { "arguments" => [ "AlgunMailer", "aviso", "deliver_now", { "args" => [ { "_aj_globalid" => "gid://corporativo504/Usuario/0" } ] } ] } ]
    fallidos = raros.map { |argumentos| Plataforma::ResumenDiario.correo_fallido(argumentos, hora) }

    assert_equal [ nil, nil, nil, nil, nil, "AlgunMailer#aviso" ], fallidos.map(&:nombre)
    assert fallidos.all? { |c| c.destinatario.nil? && c.fallo_at == hora }

    resumen = resumen()
    resumen.define_singleton_method(:ejecuciones_fallidas) { raros.map { |a| [ a, hora ] } }
    texto = PlataformaMailer.resumen_diario(usuarios(:plataforma), resumen).text_part.body.decoded
    assert_includes texto, "(6)"
    assert_includes texto, "Correo sin detalle"
  end

  test "si leer Solid Queue falla, el resumen sale igual con lo demás" do
    resumen = resumen()
    resumen.define_singleton_method(:ejecuciones_fallidas) { raise ActiveRecord::StatementInvalid, "no such table: solid_queue_jobs" }

    assert_equal [], resumen.correos_fallidos
    refute resumen.vacio?, "las empresas de las fixtures no tienen suscripción"
    assert PlataformaMailer.resumen_diario(usuarios(:plataforma), resumen).text_part.body.decoded.present?
  end

  test "en pruebas Solid Queue no tiene tablas: la consulta real no revienta" do
    assert_equal [], resumen.correos_fallidos
  end

  test "la consulta real a Solid Queue: solo los MailDeliveryJob fallidos de las últimas 24 horas" do
    conexion = SolidQueue::Record.connection
    # Las dos tablas como en db/queue_schema.rb, dentro de la transacción de la prueba (SQLite deshace el DDL).
    conexion.create_table(:solid_queue_jobs) do |t|
      t.string :queue_name, null: false
      t.string :class_name, null: false
      t.text :arguments
      t.integer :priority, default: 0, null: false
      t.string :active_job_id
      t.datetime :scheduled_at
      t.datetime :finished_at
      t.string :concurrency_key
      t.bigint :batch_id
      t.timestamps
    end
    conexion.create_table(:solid_queue_failed_executions) do |t|
      t.bigint :job_id, null: false
      t.text :error
      t.datetime :created_at, null: false
    end
    olvidar_esquema_de_solid_queue!

    ahora = Time.current
    correo = serializado("PasswordsMailer", "reset", usuarios(:cajero))
    fallido!(ahora - 2.hours, "ActionMailer::MailDeliveryJob", correo)
    fallido!(ahora - 3.hours, "RespaldoNocturnoJob", { "arguments" => [] })
    fallido!(ahora - 30.hours, "ActionMailer::MailDeliveryJob", correo)

    filas = Plataforma::ResumenDiario.new(hoy: HOY, ahora: ahora).ejecuciones_fallidas
    assert_equal 1, filas.size
    assert_kind_of Hash, filas.first.first
    fallido = Plataforma::ResumenDiario.new(hoy: HOY, ahora: ahora).correos_fallidos.sole
    assert_equal [ "PasswordsMailer#reset", "cajero@principal.test" ], [ fallido.nombre, fallido.destinatario ]
    assert_in_delta (ahora - 2.hours).to_f, fallido.fallo_at.to_f, 1
  ensure
    olvidar_esquema_de_solid_queue!
  end

  test "el job lo manda a cada usuario plataforma activo y a nadie más" do
    Usuario.create!(nombre: "Pablo Plataforma", email: "inactivo@corporativo504.test", password: "clave-segura-1",
                    plataforma: true, activo: false)

    assert_emails(1) { ResumenPlataformaJob.perform_now(hoy: HOY) }
    correo = ActionMailer::Base.deliveries.last
    assert_equal [ usuarios(:plataforma).email ], correo.to
    assert_equal "Resumen diario de #{Rails.configuration.x.app_name}: 10 de diciembre de 2026", correo.subject
  end

  private
    def resumen = Plataforma::ResumenDiario.new(hoy: HOY)

    # Las dos empresas de las fixtures con suscripción al día, sin saldo y con admin.
    def dejar_todo_al_dia!
      Suscripcion.create!(empresa: empresas(:principal), pagado_hasta: HOY + 60, monto_mensual_centavos: 2_500)
      Suscripcion.create!(empresa: empresas(:secundaria), pagado_hasta: HOY + 60, monto_mensual_centavos: 2_500)
      admin = Usuario.create!(nombre: "Sara Segunda", email: "admin@segunda.test", password: "clave-segura-1")
      Membresia.create!(empresa: empresas(:secundaria), usuario: admin, rol: "admin")
    end

    def pago(modelo, suscripcion, fecha, monto, **extra)
      modelo.create!(suscripcion: suscripcion, empresa: suscripcion.empresa, monto_centavos: monto, metodo: "transferencia",
                     pagado_el: fecha, **extra)
    end

    # Un job fallido en las tablas de Solid Queue, con SQL directo (los callbacks del modelo necesitan otras tablas).
    def fallido!(cuando, clase, argumentos)
      conexion = SolidQueue::Record.connection
      conexion.insert("INSERT INTO solid_queue_jobs (queue_name, class_name, arguments, priority, created_at, updated_at) " \
                      "VALUES ('default', #{conexion.quote(clase)}, #{conexion.quote(argumentos.to_json)}, 0, " \
                      "#{conexion.quote(cuando)}, #{conexion.quote(cuando)})")
      job_id = conexion.select_value("SELECT MAX(id) FROM solid_queue_jobs")
      conexion.insert("INSERT INTO solid_queue_failed_executions (job_id, error, created_at) " \
                      "VALUES (#{job_id}, '{}', #{conexion.quote(cuando)})")
    end

    def olvidar_esquema_de_solid_queue!
      SolidQueue::Record.connection.schema_cache.clear!
      [ SolidQueue::Job, SolidQueue::FailedExecution ].each(&:reset_column_information)
    end

    # Los argumentos como los guarda Solid Queue (solid_queue_jobs.arguments, JSON).
    def serializado(mailer, accion, *args)
      JSON.parse(ActionMailer::MailDeliveryJob.new(mailer, accion, "deliver_now", args: args).serialize.to_json)
    end
end
