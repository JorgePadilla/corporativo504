require "test_helper"

# Frente plataforma-implementacion: Suscripcion#registrar_abono! (Suscripcion::Implementacion). La implementación se
# paga una vez (L), en uno o varios abonos; un abono nunca pasa del saldo pendiente y el doble envío no duplica.
class PlataformaImplementacionTest < ActiveSupport::TestCase
  setup do
    @suscripcion = Suscripcion.create!(empresa: empresas(:principal), prueba_hasta: Date.current + 14,
                                       implementacion_centavos: 800_000)
    @usuario = usuarios(:plataforma)
  end

  def abonar(monto, **opciones)
    @suscripcion.registrar_abono!(monto_centavos: monto, metodo: "transferencia", referencia: opciones.delete(:referencia),
                                  nota: nil, pagado_el: Date.current, usuario: @usuario, **opciones)
  end

  test "un pago único por el saldo completo deja la implementación pagada" do
    assert_equal :pendiente, @suscripcion.estado_implementacion

    resultado = abonar(800_000, referencia: "BAC 991")
    refute resultado.repetido?
    abono = resultado.abono
    assert abono.persisted?
    assert_equal [ 800_000, "transferencia", "BAC 991", @usuario, empresas(:principal).id ],
                 [ abono.monto_centavos, abono.metodo, abono.referencia, abono.registrado_por, abono.empresa_id ]
    assert_equal [ 800_000, 0, :pagada ],
                 [ @suscripcion.implementacion_pagada_centavos, @suscripcion.saldo_implementacion_centavos, @suscripcion.estado_implementacion ]
  end

  test "dos abonos: el saldo cuadra después de cada uno" do
    abonar(350_050)
    assert_equal [ 350_050, 449_950, :pendiente ],
                 [ @suscripcion.implementacion_pagada_centavos, @suscripcion.saldo_implementacion_centavos, @suscripcion.estado_implementacion ]

    abonar(449_950)
    assert_equal [ 800_000, 0, :pagada ],
                 [ @suscripcion.implementacion_pagada_centavos, @suscripcion.saldo_implementacion_centavos, @suscripcion.estado_implementacion ]
    assert_equal 2, @suscripcion.pagos_implementacion.count
    assert_equal @suscripcion.implementacion_centavos,
                 @suscripcion.implementacion_pagada_centavos + @suscripcion.saldo_implementacion_centavos
  end

  test "un abono mayor que el saldo pendiente se rechaza y no queda nada" do
    abonar(500_000)

    error = assert_raises(ActiveRecord::RecordInvalid) { abonar(300_001) }
    assert_includes error.record.errors.full_messages.to_sentence, "El abono de L 3,000.01 pasa del saldo pendiente de L 3,000.00"
    refute error.record.persisted?
    assert_equal [ 1, 300_000 ], [ @suscripcion.pagos_implementacion.count, @suscripcion.saldo_implementacion_centavos ]
  end

  test "pagada, sin pactar, fecha futura o método desconocido: se rechaza" do
    abonar(800_000)
    error = assert_raises(ActiveRecord::RecordInvalid) { abonar(1) }
    assert_includes error.record.errors.full_messages.to_sentence, "ya está pagada"

    sin_pactar = Suscripcion.create!(empresa: empresas(:secundaria), prueba_hasta: Date.current + 14)
    assert_equal :sin_pactar, sin_pactar.estado_implementacion
    error = assert_raises(ActiveRecord::RecordInvalid) do
      sin_pactar.registrar_abono!(monto_centavos: 100, metodo: "efectivo", pagado_el: Date.current, usuario: @usuario)
    end
    assert_includes error.record.errors.full_messages.to_sentence, "Primero escriba el monto pactado"

    @suscripcion.update!(implementacion_centavos: 1_000_000)
    error = assert_raises(ActiveRecord::RecordInvalid) do
      @suscripcion.registrar_abono!(monto_centavos: 100, metodo: "efectivo", pagado_el: Date.current + 1, usuario: @usuario)
    end
    assert error.record.errors.key?(:pagado_el)
    error = assert_raises(ActiveRecord::RecordInvalid) do
      @suscripcion.registrar_abono!(monto_centavos: 100, metodo: "bitcoin", pagado_el: Date.current, usuario: @usuario)
    end
    assert error.record.errors.key?(:metodo)
    assert_equal 1, PagoImplementacion.count
  end

  test "el doble envío (la misma pantalla dos veces) no duplica el abono" do
    visto = 0
    primero = abonar(400_000, referencia: "Dep 55", ultimo_abono_visto: visto)
    segundo = abonar(400_000, referencia: "Dep 55", ultimo_abono_visto: visto)

    refute primero.repetido?
    assert segundo.repetido?
    assert_equal primero.abono, segundo.abono
    assert_equal [ 1, 400_000 ], [ @suscripcion.pagos_implementacion.count, @suscripcion.saldo_implementacion_centavos ]
  end

  test "el doble envío de un pago único no da error de saldo: devuelve el que ya estaba" do
    abonar(800_000, ultimo_abono_visto: 0)
    assert abonar(800_000, ultimo_abono_visto: 0).repetido?
    assert_equal 1, @suscripcion.pagos_implementacion.count
  end

  test "dos abonos iguales desde dos cargas de la pantalla se registran los dos" do
    primero = abonar(200_000, ultimo_abono_visto: 0)
    segundo = abonar(200_000, ultimo_abono_visto: primero.abono.id)

    refute segundo.repetido?
    assert_equal [ 2, 400_000 ], [ @suscripcion.pagos_implementacion.count, @suscripcion.saldo_implementacion_centavos ]
  end

  test "una pantalla vieja con otro abono no se toma por repetida, pero sigue con el tope del saldo" do
    abonar(600_000, ultimo_abono_visto: 0)
    refute abonar(100_000, ultimo_abono_visto: 0).repetido?
    assert_raises(ActiveRecord::RecordInvalid) { abonar(100_001, ultimo_abono_visto: 0) }
    assert_equal 100_000, @suscripcion.saldo_implementacion_centavos
  end

  test "el saldo se relee de la base: un objeto viejo no deja pasar del pactado" do
    vieja = Suscripcion.find(@suscripcion.id)
    abonar(700_000)

    error = assert_raises(ActiveRecord::RecordInvalid) do
      vieja.registrar_abono!(monto_centavos: 200_000, metodo: "efectivo", pagado_el: Date.current, usuario: @usuario)
    end
    assert_includes error.record.errors.full_messages.to_sentence, "saldo pendiente de L 1,000.00"
    assert_equal 700_000, @suscripcion.implementacion_pagada_centavos
  end

  test "el pactado no puede quedar por debajo de lo ya abonado" do
    abonar(500_000)

    refute @suscripcion.update(implementacion_centavos: 499_999)
    assert_includes @suscripcion.errors.full_messages.to_sentence, "no puede ser menor que lo ya abonado (L 5,000.00)"
    assert_equal 800_000, @suscripcion.reload.implementacion_centavos

    assert @suscripcion.update(implementacion_centavos: 500_000), "igual a lo abonado sí: queda pagada"
    assert_equal :pagada, @suscripcion.estado_implementacion
    assert @suscripcion.update(monto_mensual_centavos: 3_000), "otros cambios de la suscripción no pasan por esta regla"
  end
end
