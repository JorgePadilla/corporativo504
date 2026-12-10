# Frente dueño: admin (docs/CONTRATOS.md). Aquí va lo que ese frente agrega a Usuario,
# para no editar app/models/usuario.rb (que es de la fundación).
module Usuario::Administracion
  extend ActiveSupport::Concern

  # "Reenviar invitación" (frente correo-invitaciones): como máximo una vez en este lapso por usuario, contado desde
  # usuarios.invitado_at (lo pone también el alta).
  REENVIO_INVITACION_CADA = 5.minutes

  # Reenvía el correo de bienvenida (enlace nuevo de Usuario::INVITACION_VIGENCIA) a una cuenta pendiente, desde su
  # membresía en una empresa. with_lock: dos clics a la vez no mandan dos correos (el segundo ve el invitado_at del
  # primero). El correo sale después de soltar el bloqueo.
  #
  #   usuario.reenviar_invitacion!(membresia:, invitado_por: Current.usuario)
  #   # => :enviada | :reciente | :ya_creo_contrasena | :inactivo
  def reenviar_invitacion!(membresia:, invitado_por: nil)
    resultado = with_lock do
      if !activo? || !membresia.activa then :inactivo
      elsif !pendiente_de_invitacion? then :ya_creo_contrasena
      elsif invitado_at&.after?(REENVIO_INVITACION_CADA.ago) then :reciente
      else
        update!(invitado_at: Time.current)
        :enviada
      end
    end
    InvitacionesMailer.bienvenida(self, membresia.empresa, invitado_por).deliver_later if resultado == :enviada
    resultado
  end

  # Aviso para la pantalla según lo que devolvió reenviar_invitacion!.
  def aviso_reenvio_invitacion(resultado)
    case resultado
    when :enviada
      horas = (Usuario::INVITACION_VIGENCIA / 1.hour).to_i
      "Le reenviamos a #{email} la invitación para crear su contraseña (vence en #{horas} horas)."
    when :reciente then "Ya se envió hace un momento; espere unos minutos."
    when :ya_creo_contrasena then "#{nombre} ya creó su contraseña: no hace falta reenviar la invitación."
    else "#{nombre} está desactivado en esta empresa: actívelo antes de reenviar la invitación."
    end
  end
end
