require "test_helper"

# Datos de la plataforma (consola super admin): suscripción, sus pagos y la bitácora de soporte. No son tenant.
class PlataformaDatosTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
    @suscripcion = Suscripcion.create!(empresa: @empresa, prueba_hasta: Date.new(2026, 12, 21), monto_mensual_centavos: 2_500)
  end

  test "una suscripción por empresa, con ciclo mensual o anual" do
    otra = Suscripcion.new(empresa: @empresa)
    refute otra.valid?
    assert otra.errors.key?(:empresa_id)
    assert_raises(ActiveRecord::RecordNotUnique) { otra.save!(validate: false) }

    refute Suscripcion.new(empresa: empresas(:secundaria), ciclo_meses: 6).valid?
    refute Suscripcion.new(empresa: empresas(:secundaria), monto_mensual_centavos: -1).valid?
    assert_equal @suscripcion, @empresa.reload.suscripcion
  end

  test "un pago necesita monto, meses de 1 a 24, método conocido y la misma empresa" do
    pago = PagoSuscripcion.new(suscripcion: @suscripcion, empresa: @empresa, monto_centavos: 2_500, meses: 1,
                               metodo: "transferencia", pagado_el: Date.new(2026, 12, 7), registrado_por: usuarios(:plataforma))
    assert pago.valid?, pago.errors.full_messages.to_sentence

    { monto_centavos: 0, meses: 25, metodo: "bitcoin", pagado_el: nil, empresa: empresas(:secundaria) }.each do |campo, valor|
      malo = pago.dup.tap { |p| p.public_send("#{campo}=", valor) }
      refute malo.valid?, "#{campo} = #{valor.inspect}"
    end
  end

  test "estado con la fecha de Honduras: prueba, activa, por vencer, vencida (con gracia), suspendida y sin control" do
    hoy = Date.new(2026, 12, 10)
    s = Suscripcion.new(empresa: empresas(:secundaria), prueba_hasta: hoy + 3)
    assert_equal :prueba, s.estado(hoy: hoy)
    s.prueba_hasta = hoy - 1
    assert_equal [ :vencida, true ], [ s.estado(hoy: hoy), s.en_gracia?(hoy: hoy) ]

    s.pagado_hasta = hoy + 8
    assert_equal :activa, s.estado(hoy: hoy)
    s.pagado_hasta = hoy + 7
    assert_equal :por_vencer, s.estado(hoy: hoy)
    s.pagado_hasta = hoy
    assert_equal :por_vencer, s.estado(hoy: hoy), "el día del vencimiento todavía puede usarlo"
    s.pagado_hasta = hoy - 5
    assert_equal [ :vencida, true ], [ s.estado(hoy: hoy), s.en_gracia?(hoy: hoy) ]
    s.pagado_hasta = hoy - 6
    assert_equal [ :vencida, false ], [ s.estado(hoy: hoy), s.en_gracia?(hoy: hoy) ]

    s.suspendida_manual = true
    assert_equal :suspendida, s.estado(hoy: hoy)
    assert_equal :sin_control, Suscripcion.estado_de(nil)
    refute Suscripcion.new(empresa: empresas(:secundaria)).valid?, "sin prueba ni pago no se sabe cuándo vence"
  end

  test "implementación pactada en lempiras: abonos y saldo pendiente" do
    @suscripcion.update!(implementacion_centavos: 800_000)
    refute Suscripcion.new(empresa: empresas(:secundaria), implementacion_centavos: -1).valid?
    assert_equal 800_000, @suscripcion.saldo_implementacion_centavos

    abono = { suscripcion: @suscripcion, empresa: @empresa, metodo: "deposito", pagado_el: Date.new(2026, 12, 9),
              registrado_por: usuarios(:plataforma) }
    PagoImplementacion.create!(abono.merge(monto_centavos: 400_000))
    assert_equal [ 400_000, 400_000 ], [ @suscripcion.implementacion_pagada_centavos, @suscripcion.saldo_implementacion_centavos ]
    PagoImplementacion.create!(abono.merge(monto_centavos: 400_000))
    assert_equal 0, @suscripcion.saldo_implementacion_centavos

    { monto_centavos: 0, metodo: "bitcoin", pagado_el: nil, empresa: empresas(:secundaria) }.each do |campo, valor|
      refute PagoImplementacion.new(abono.merge(monto_centavos: 1_000, campo => valor)).valid?, "#{campo} = #{valor.inspect}"
    end
  end

  test "el acceso de soporte es solo de usuarios plataforma, con motivo, y vence a la hora" do
    acceso = AccesoSoporte.new(usuario: usuarios(:plataforma), empresa: @empresa, motivo: "  Cargar el CAI  ",
                               inicio_at: Time.zone.parse("2026-12-07 10:00"))
    assert acceso.valid?
    assert_equal "Cargar el CAI", acceso.motivo
    assert_equal Time.zone.parse("2026-12-07 11:00"), acceso.expira_at

    refute AccesoSoporte.new(usuario: usuarios(:admin), empresa: @empresa, motivo: "x", inicio_at: Time.current).valid?
    refute AccesoSoporte.new(usuario: usuarios(:plataforma), empresa: @empresa, motivo: " ", inicio_at: Time.current).valid?
  end

  test "un acceso de soporte vale mientras no se cierre ni pase la hora, con usuario y empresa activos" do
    inicio = Time.zone.parse("2026-12-12 09:00")
    acceso = AccesoSoporte.create!(usuario: usuarios(:plataforma), empresa: @empresa, motivo: "Revisar", inicio_at: inicio)

    assert acceso.vigente?(inicio + 59.minutes)
    refute acceso.vigente?(inicio + 1.hour)

    @empresa.update!(activa: false)
    refute acceso.reload.vigente?(inicio + 5.minutes)
    @empresa.update!(activa: true)
    usuarios(:plataforma).update!(activo: false)
    refute acceso.reload.vigente?(inicio + 5.minutes)
  end

  test "cerrar un acceso anota el fin una sola vez, nunca después del vencimiento" do
    inicio = Time.zone.parse("2026-12-12 09:00")
    acceso = AccesoSoporte.create!(usuario: usuarios(:plataforma), empresa: @empresa, motivo: "Revisar", inicio_at: inicio)

    acceso.cerrar!(inicio + 3.hours)
    assert_equal inicio + 1.hour, acceso.fin_at
    refute acceso.vigente?(inicio + 5.minutes)

    acceso.cerrar!(inicio + 4.hours)
    assert_equal inicio + 1.hour, acceso.reload.fin_at
  end

  test "ultimo_acceso_at empieza vacío (usuario sin activar)" do
    assert_nil usuarios(:cajero).ultimo_acceso_at
  end
end
