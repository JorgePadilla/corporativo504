# Fundación: login, contraseña, escoger empresa. No se edita en los frentes.
resource :session, only: %i[ new create destroy ], path: "sesion"
resources :passwords, param: :token, only: %i[ new create edit update ], path: "contrasena"
resource :seleccion_empresa, only: %i[ show update ], path: "empresa", controller: "seleccion_empresa"
get "sin-acceso", to: "sin_acceso#show", as: :sin_acceso
