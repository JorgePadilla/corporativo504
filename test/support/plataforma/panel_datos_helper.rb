# Datos del panel de ingresos (frente plataforma-panel) para sus pruebas. HOY está a mitad de año a propósito: en
# diciembre "este año" y "los últimos 12 meses" coinciden y esconderían un error.
#
#   crear_datos_del_panel!   # => { a: Empresa, b: ..., sin_control: ... } con suscripciones y pagos en USD y en lempiras
#
# Cuadre (centavos), con HOY = 15/06/2026 (ventana de 12 meses: 01/07/2025 a 30/06/2026):
#   MRR (activa + por vencer)          7_595 + 5_000                         = 12_595 USD
#   cobrado junio  suscripciones       7_595 + 5_000                         = 12_595 USD
#                  implementaciones    300_000                                         L
#   cobrado 2026   suscripciones       7_595 + 7_595 + 15_000 + 5_000        = 35_190 USD
#                  implementaciones    300_000 + 300_000                     = 600_000 L
#   tabla 12 meses suscripciones       35_190 + 7_595 (dic 2025)             = 42_785 USD (el de 30/06/2025 queda fuera)
#                  implementaciones    600_000 + 200_000 (ago 2025)          = 800_000 L
#   por cobrar     a: 800_000 − 500_000 = 300_000; b: 300_000 − 300_000 = 0  = 300_000 L
module PanelDatosHelper
  HOY = Date.new(2026, 6, 15)

  def crear_datos_del_panel!
    a = empresas(:principal)
    b = empresas(:secundaria)
    nuevas = %w[sin_control prueba vencida suspendida].index_with { |clave| Empresa.create!(razon_social: "Empresa #{clave.humanize}, S. A.") }

    sa = Suscripcion.create!(empresa: a, pagado_hasta: HOY + 45, monto_mensual_centavos: 7_595, implementacion_centavos: 800_000)
    sb = Suscripcion.create!(empresa: b, pagado_hasta: HOY + 5, monto_mensual_centavos: 5_000, implementacion_centavos: 300_000)
    Suscripcion.create!(empresa: nuevas["prueba"], prueba_hasta: HOY + 3, monto_mensual_centavos: 2_500)
    Suscripcion.create!(empresa: nuevas["vencida"], pagado_hasta: HOY - 14, monto_mensual_centavos: 4_000)
    Suscripcion.create!(empresa: nuevas["suspendida"], pagado_hasta: HOY + 60, monto_mensual_centavos: 9_000, suspendida_manual: true)

    { Date.new(2026, 6, 3) => 7_595, Date.new(2026, 1, 10) => 7_595, Date.new(2025, 12, 20) => 7_595,
      Date.new(2025, 6, 30) => 7_595 }.each { |fecha, monto| pago_suscripcion!(sa, fecha, monto) }
    { Date.new(2026, 6, 14) => 5_000, Date.new(2026, 3, 1) => 15_000 }.each { |fecha, monto| pago_suscripcion!(sb, fecha, monto) }
    { Date.new(2026, 6, 10) => 300_000, Date.new(2025, 8, 15) => 200_000 }.each { |fecha, monto| abono!(sa, fecha, monto) }
    abono!(sb, Date.new(2026, 2, 2), 300_000)

    { a: a, b: b, **nuevas.transform_keys(&:to_sym) }
  end

  def pago_suscripcion!(suscripcion, fecha, monto)
    PagoSuscripcion.create!(suscripcion: suscripcion, empresa: suscripcion.empresa, monto_centavos: monto, meses: 1,
                            metodo: "transferencia", pagado_el: fecha)
  end

  def abono!(suscripcion, fecha, monto)
    PagoImplementacion.create!(suscripcion: suscripcion, empresa: suscripcion.empresa, monto_centavos: monto,
                               metodo: "deposito", pagado_el: fecha)
  end
end
