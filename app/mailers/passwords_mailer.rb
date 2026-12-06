class PasswordsMailer < ApplicationMailer
  def reset(usuario)
    @usuario = usuario
    mail subject: "Cambie su contraseña", to: usuario.email
  end
end
