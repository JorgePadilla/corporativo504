# frozen_string_literal: true

# Ayudante de prueba del frente admin: una cuenta nueva no tiene contraseña conocida; la persona la crea con el
# enlace que le llega al correo (PasswordsMailer.reset). Esto hace ese camino en una prueba de integración.
#
#   include AdminCorreoHelper
#   crear_contrasena_desde_correo!("nueva@principal.test", "clave-segura-1")
module AdminCorreoHelper
  # Entrega los correos pendientes, toma el último enlace enviado a ese correo y fija la contraseña con él.
  def crear_contrasena_desde_correo!(email, clave)
    perform_enqueued_jobs
    correo = ActionMailer::Base.deliveries.reverse.find { |mensaje| mensaje.to == [ email ] }
    assert correo, "no se envió ningún correo a #{email}"
    token = correo.text_part.decoded[%r{/contrasena/([^/\s]+)/edit}, 1]
    assert token, "el correo a #{email} no trae el enlace para crear la contraseña"

    patch password_path(token), params: { password: clave, password_confirmation: clave }
    assert_redirected_to new_session_path
  end
end
