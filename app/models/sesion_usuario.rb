# Sesión de login (generador de autenticación de Rails 8). empresa = empresa activa (nil hasta escogerla).
class SesionUsuario < ApplicationRecord
  self.table_name = "sesiones_usuario"

  belongs_to :usuario
  belongs_to :empresa, optional: true
end
