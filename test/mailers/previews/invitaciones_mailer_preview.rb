# Vista previa en /rails/mailers/invitaciones_mailer (solo desarrollo).
class InvitacionesMailerPreview < ActionMailer::Preview
  def bienvenida = InvitacionesMailer.bienvenida(usuario, empresa, invitado_por)
  def agregado = InvitacionesMailer.agregado(usuario, empresa, invitado_por)

  private
    def usuario = Usuario.where(plataforma: false).first || Usuario.first
    def empresa = usuario.empresas.first || Empresa.first
    def invitado_por = Usuario.where.not(id: usuario.id).first
end
