# Frente correo-invitaciones: crear la contraseña con el enlace de la invitación (sin sesión).
# Rutas a mano: el inflector (inglés) singularizaría "invitaciones" como "invitacione", y config/initializers/inflections.rb
# es de la fundación. Helpers: edit_invitacion_path(token) y invitacion_path(token).
get "invitacion/:token/edit", to: "invitaciones#edit", as: :edit_invitacion
patch "invitacion/:token", to: "invitaciones#update", as: :invitacion
put "invitacion/:token", to: "invitaciones#update"
