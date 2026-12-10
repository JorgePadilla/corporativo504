# frozen_string_literal: true

# Ayudante de prueba del frente admin: una cuenta nueva no tiene contraseña conocida; la persona la crea con el
# enlace de la invitación que le llega al correo (InvitacionesMailer#bienvenida) y queda con sesión iniciada.
# Esto hace ese camino en una prueba de integración.
#
#   include AdminCorreoHelper
#   crear_contrasena_desde_correo!("nueva@principal.test", "clave-segura-1")
module AdminCorreoHelper
  # Entrega los correos pendientes, toma el último enlace de invitación enviado a ese correo y crea la contraseña
  # con él (entra directo: la prueba sigue con la sesión de esa persona).
  def crear_contrasena_desde_correo!(email, clave)
    perform_enqueued_jobs
    correo = ActionMailer::Base.deliveries.reverse.find { |mensaje| mensaje.to == [ email ] }
    assert correo, "no se envió ningún correo a #{email}"
    token = correo.text_part.decoded[%r{/invitacion/([^/\s]+)/edit}, 1]
    assert token, "el correo a #{email} no trae el enlace para crear la contraseña"

    patch invitacion_path(token), params: { password: clave, password_confirmation: clave }
    assert_response :redirect
    refute_equal new_password_url, response.location, "el enlace de invitación de #{email} no sirvió"
    assert cookies[:session_id].present?, "#{email} no quedó con sesión después de crear su contraseña"
  end
end
