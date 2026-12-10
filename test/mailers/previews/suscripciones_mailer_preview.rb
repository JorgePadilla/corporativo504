# Vista previa en /rails/mailers (solo desarrollo). Suscripciones sin guardar: no hace falta tenerlas en la base.
class SuscripcionesMailerPreview < ActionMailer::Preview
  def por_vencer_pagada = SuscripcionesMailer.por_vencer(pagada(3), admin, 3)
  def por_vencer_prueba = SuscripcionesMailer.por_vencer(prueba(7), admin, 7)
  def vence_hoy = SuscripcionesMailer.por_vencer(pagada(0), admin, 0)
  def vencida_pagada = SuscripcionesMailer.vencida(pagada(-1), admin)
  def vencida_prueba = SuscripcionesMailer.vencida(prueba(-1), admin)

  private
    def admin = Membresia.find_by(rol: "admin")&.usuario || Usuario.first
    def empresa = Empresa.first

    def pagada(dias) = Suscripcion.new(empresa: empresa, pagado_hasta: Date.current + dias, monto_mensual_centavos: 2_500)
    def prueba(dias) = Suscripcion.new(empresa: empresa, prueba_hasta: Date.current + dias, monto_mensual_centavos: 2_500)
end
