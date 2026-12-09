require "test_helper"

# Panel de ingresos de la consola plataforma: USD y lempiras por separado, y cuadran entre KPIs y tabla mensual.
class Plataforma::PanelTest < ActiveSupport::TestCase
  include PanelDatosHelper

  setup do
    @empresas = crear_datos_del_panel!
    @panel = Plataforma::Panel.new(hoy: HOY)
  end

  test "MRR, cobrado del mes y del año, y por cobrar, sin mezclar monedas" do
    assert_equal 12_595, @panel.mrr_centavos
    assert_equal [ 12_595, 300_000 ], @panel.cobrado_mes.to_h.values_at(:suscripciones_centavos, :implementaciones_centavos)
    assert_equal [ 35_190, 600_000 ], @panel.cobrado_anio.to_h.values_at(:suscripciones_centavos, :implementaciones_centavos)
    assert_equal 300_000, @panel.implementacion_por_cobrar_centavos
  end

  test "ingresos por mes: 12 meses del más reciente al más viejo, y la tabla cuadra con los KPIs" do
    meses = @panel.ingresos_por_mes
    assert_equal 12, meses.size
    assert_equal [ Date.new(2026, 6, 1), Date.new(2025, 7, 1) ], [ meses.first.mes, meses.last.mes ]
    assert_equal [ 12_595, 300_000 ], [ meses.first.suscripciones_centavos, meses.first.implementaciones_centavos ]

    assert_equal 42_785, meses.sum(&:suscripciones_centavos), "el pago del 30/06/2025 queda fuera de la ventana"
    assert_equal 800_000, meses.sum(&:implementaciones_centavos)
    diciembre = meses.find { |m| m.mes == Date.new(2025, 12, 1) }
    assert_equal [ 7_595, 0 ], [ diciembre.suscripciones_centavos, diciembre.implementaciones_centavos ]

    del_anio = meses.select { |m| m.mes.year == 2026 }
    assert_equal @panel.cobrado_anio.suscripciones_centavos, del_anio.sum(&:suscripciones_centavos)
    assert_equal @panel.cobrado_anio.implementaciones_centavos, del_anio.sum(&:implementaciones_centavos)
    total_pagos = PagoSuscripcion.where(pagado_el: Date.new(2025, 7, 1)..Date.new(2026, 6, 30)).sum(:monto_centavos)
    assert_equal total_pagos, meses.sum(&:suscripciones_centavos)
  end

  test "empresas por estado, con sin_control y los seis estados" do
    assert_equal({ prueba: 1, activa: 1, por_vencer: 1, vencida: 1, suspendida: 1, sin_control: 1 }, @panel.conteo_por_estado)
    assert_equal Empresa.count, @panel.conteo_por_estado.values.sum
  end

  test "una fila por empresa con tiendas, planes, usuarios activos, implementación y último pago" do
    a = @panel.filas.find { |f| f.empresa == @empresas[:a] }
    assert_equal [ :activa, 2, { "pro" => 1, "total" => 1 }, 5, 2 ],
                 [ a.estado, a.tiendas, a.planes, a.usuarios_activos, a.admins_activos ], "sin la membresía inactiva ni el usuario desactivado"
    assert_equal [ 7_595, 800_000, 500_000, 300_000, Date.new(2026, 6, 10) ],
                 [ a.monto_mensual_centavos, a.implementacion_centavos, a.implementacion_pagada_centavos,
                   a.saldo_implementacion_centavos, a.ultimo_pago_el ]

    b = @panel.filas.find { |f| f.empresa == @empresas[:b] }
    assert_equal [ :por_vencer, 1, { "basico" => 1 }, 2, 0, 0, Date.new(2026, 6, 14) ],
                 [ b.estado, b.tiendas, b.planes, b.usuarios_activos, b.admins_activos, b.saldo_implementacion_centavos, b.ultimo_pago_el ]

    nueva = @panel.filas.find { |f| f.empresa == @empresas[:sin_control] }
    assert_equal [ :sin_control, 0, {}, 0, nil, nil, 0 ],
                 [ nueva.estado, nueva.tiendas, nueva.planes, nueva.usuarios_activos, nueva.monto_mensual_centavos,
                   nueva.vence_el, nueva.saldo_implementacion_centavos ]
  end

  test "filtra por estado; un estado desconocido no filtra" do
    assert_equal [ @empresas[:vencida] ], @panel.filas(estado: "vencida").map(&:empresa)
    assert_equal [ @empresas[:sin_control] ], @panel.filas(estado: :sin_control).map(&:empresa)
    assert_equal Empresa.count, @panel.filas(estado: "inventado").size
    assert_equal Empresa.count, @panel.filas(estado: "").size
  end

  test "requieren atención: vence en 7 días (también una prueba) o venció, sin suscripción, saldo y sin admin" do
    avisos = @panel.requieren_atencion.map { |aviso| [ aviso.fila.empresa, aviso.tipo ] }
    e = @empresas

    assert_includes avisos, [ e[:b], :vence ]
    assert_includes avisos, [ e[:prueba], :vence ]
    assert_includes avisos, [ e[:vencida], :vence ]
    refute_includes avisos, [ e[:suspendida], :vence ], "la suspendida a mano no avisa por vencimiento"
    refute_includes avisos, [ e[:a], :vence ]
    assert_includes avisos, [ e[:sin_control], :sin_suscripcion ]
    assert_includes avisos, [ e[:a], :saldo_implementacion ]
    refute_includes avisos, [ e[:b], :saldo_implementacion ]
    assert_includes avisos, [ e[:b], :sin_admin ]
    assert_includes avisos, [ e[:sin_control], :sin_admin ]
    refute_includes avisos, [ e[:a], :sin_admin ]

    e[:sin_control].update!(activa: false)
    avisos = Plataforma::Panel.new(hoy: HOY).requieren_atencion.map { |aviso| [ aviso.fila.empresa, aviso.tipo ] }
    refute_includes avisos, [ e[:sin_control], :sin_suscripcion ], "una empresa desactivada no pide suscripción ni admin"
  end
end
