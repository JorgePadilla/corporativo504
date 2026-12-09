# Vista previa en /rails/mailers (solo desarrollo). Cada frente de correo agrega la suya en esta carpeta.
class PasswordsMailerPreview < ActionMailer::Preview
  def reset = PasswordsMailer.reset(Usuario.first)
end
