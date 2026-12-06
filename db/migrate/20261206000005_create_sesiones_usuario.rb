# Sesiones de login (generador de autenticación de Rails 8). empresa_id = empresa activa.
class CreateSesionesUsuario < ActiveRecord::Migration[8.1]
  def change
    create_table :sesiones_usuario do |t|
      t.references :usuario, null: false, foreign_key: true
      t.references :empresa, foreign_key: true # NULL hasta escoger empresa
      t.string :ip_address
      t.string :user_agent
      t.timestamps
    end
  end
end
