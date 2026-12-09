# Ayudantes para las vistas de correo (ApplicationMailer los incluye). Estilos en línea: los clientes de correo
# ignoran las clases. Lo usan todos los frentes de correo.
module CorreoHelper
  # Botón principal del correo, con el enlace también en texto debajo (algunos clientes bloquean los botones).
  def boton_correo(texto, url)
    boton = link_to(texto, url, style: "display:inline-block; background:#4F46E5; color:#FFFFFF; text-decoration:none; " \
                                       "font-weight:600; padding:12px 20px; border-radius:8px;")
    respaldo = tag.p(style: "margin:16px 0 0; font-size:12px; color:#6B7280; word-break:break-all;") do
      safe_join([ "Si el botón no funciona, copie este enlace en su navegador: ", link_to(url, url, style: "color:#4F46E5;") ])
    end
    tag.p(boton, style: "margin:24px 0 0;") + respaldo
  end
end
