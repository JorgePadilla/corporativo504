require "test_helper"

# Suscripcion#registrar_pago!: mueve pagado_hasta desde el mayor entre hoy y el vencimiento, y un doble envío del
# mismo formulario (mismo token) no registra otro pago. Montos en centavos de USD (Integer).
class SuscripcionRegistrarPagoTest < ActiveSupport::TestCase
  HOY = Date.new(2026, 12, 10)

  setup do
    travel_to Time.zone.local(2026, 12, 10, 9, 0)
    @suscripcion = Suscripcion.create!(empresa: empresas(:principal), prueba_hasta: HOY + 4, monto_mensual_centavos: 2_500)
  end

  def pagar(token: @suscripcion.token_pago, **datos)
    @suscripcion.registrar_pago!(**{ monto_centavos: 2_500, meses: 1, metodo: "transferencia", referencia: "TR-1", nota: nil,
                                     pagado_el: HOY, usuario: usuarios(:plataforma), token: token }.merge(datos))
  end

  test "vigente: cuenta desde el vencimiento actual (aunque sea el fin de la prueba)" do
    pago = pagar(meses: 1)
    assert pago.previously_new_record?
    assert_equal [ HOY + 4 + 1.month, :activa ], [ @suscripcion.reload.pagado_hasta, @suscripcion.estado ]
    assert_equal [ 2_500, empresas(:principal).id, usuarios(:plataforma).id ], pago.values_at(:monto_centavos, :empresa_id, :registrado_por_id)

    pagar(meses: 12, referencia: "TR-2")
    assert_equal HOY + 4 + 13.months, @suscripcion.reload.pagado_hasta
  end

  test "vencida: cuenta desde hoy, no desde la fecha vieja" do
    @suscripcion.update!(pagado_hasta: HOY - 20)
    assert_equal :vencida, @suscripcion.estado
    pagar(meses: 2)
    assert_equal HOY + 2.months, @suscripcion.reload.pagado_hasta
  end

  test "vence hoy: cuenta desde hoy" do
    @suscripcion.update!(pagado_hasta: HOY)
    pagar
    assert_equal HOY + 1.month, @suscripcion.reload.pagado_hasta
  end

  test "doble envío del mismo formulario: devuelve el pago ya registrado y no mueve la fecha otra vez" do
    token = @suscripcion.token_pago
    primero = pagar(token: token)
    hasta = @suscripcion.reload.pagado_hasta

    segundo = assert_no_difference(-> { PagoSuscripcion.count }) { pagar(token: token) }
    assert_equal primero, segundo
    refute segundo.previously_new_record?
    assert_equal hasta, @suscripcion.reload.pagado_hasta
  end

  test "formulario viejo con otro pago: se rechaza para que lo revisen" do
    token = @suscripcion.token_pago
    pagar(token: token)
    error = assert_raises(Suscripcion::PagoRechazado) { pagar(token: token, monto_centavos: 5_000, referencia: "TR-9") }
    assert_match "Se registró otro pago", error.message
    assert_equal 1, @suscripcion.pagos.count
  end

  test "un segundo pago igual desde un formulario nuevo sí se registra" do
    pagar
    assert_difference(-> { PagoSuscripcion.count }) { pagar }
    assert_equal HOY + 4 + 2.months, @suscripcion.reload.pagado_hasta
  end

  test "token que falta, alterado o de otra suscripción: se rechaza sin registrar" do
    otra = Suscripcion.create!(empresa: empresas(:secundaria), prueba_hasta: HOY + 4)
    [ nil, "", "basura", "#{@suscripcion.token_pago}x", otra.token_pago ].each do |token|
      assert_raises(Suscripcion::PagoRechazado, token.inspect) { pagar(token: token) }
    end
    assert_equal [ 0, nil ], [ PagoSuscripcion.count, @suscripcion.reload.pagado_hasta ]
  end

  test "un pago no válido no mueve la fecha (transacción)" do
    assert_raises(ActiveRecord::RecordInvalid) { pagar(metodo: "bitcoin") }
    assert_raises(ActiveRecord::RecordInvalid) { pagar(monto_centavos: 0) }
    assert_raises(Suscripcion::PagoRechazado) { pagar(pagado_el: HOY + 1) }
    assert_equal [ 0, nil ], [ PagoSuscripcion.count, @suscripcion.reload.pagado_hasta ]
  end

  test "dólares escritos a centavos Integer, sin Float" do
    assert_equal [ 2_500, 125_050, 7_595, 7_595, nil ],
                 [ "25", "1,250.50", "US$ 75.95", "$75.95", "" ].map { |texto| Suscripcion.centavos_usd(texto) }
    [ "1,5", "-5", "12.345", "abc", "100,000.01" ].each do |texto|
      assert_raises(ArgumentError, texto) { Suscripcion.centavos_usd(texto) }
    end
  end
end
