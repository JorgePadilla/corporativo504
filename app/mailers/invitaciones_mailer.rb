# Correos de invitación (frente correo-invitaciones, docs/CONTRATOS.md "Correo"). Corren en un job sin tenant:
# solo leen Usuario y Empresa, que no son tenant.
#
#   InvitacionesMailer.bienvenida(usuario, empresa, invitado_por).deliver_later  # cuenta pendiente: crear contraseña
#   InvitacionesMailer.agregado(usuario, empresa, invitado_por).deliver_later    # ya tenía cuenta: aviso sin enlace
#
# invitado_por (Usuario) puede ser nil (p. ej. una alta desde la terminal).
class InvitacionesMailer < ApplicationMailer
  def bienvenida(usuario, empresa, invitado_por = nil)
    preparar(usuario, empresa, invitado_por)
    @token = usuario.generate_token_for(:invitacion)
    @vigencia_horas = (Usuario::INVITACION_VIGENCIA / 1.hour).to_i
    mail to: usuario.email, subject: "Lo invitaron a #{empresa.nombre_visible} en #{Rails.configuration.x.app_name}"
  end

  def agregado(usuario, empresa, invitado_por = nil)
    preparar(usuario, empresa, invitado_por)
    mail to: usuario.email, subject: "Lo agregaron a #{empresa.nombre_visible} en #{Rails.configuration.x.app_name}"
  end

  private
    def preparar(usuario, empresa, invitado_por)
      @usuario = usuario
      @empresa = empresa
      @invitado_por = invitado_por
    end
end
