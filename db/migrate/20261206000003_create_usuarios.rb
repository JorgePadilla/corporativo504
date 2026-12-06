# Global: sin empresa_id ni acts_as_tenant. Un correo para todo el sistema.
class CreateUsuarios < ActiveRecord::Migration[8.1]
  def change
    create_table :usuarios do |t|
      t.string :nombre, null: false
      t.string :email, null: false, collation: "NOCASE", index: { unique: true }
      t.string :password_digest, null: false
      t.boolean :activo, null: false, default: true
      t.boolean :plataforma, null: false, default: false # administra el SaaS (consola plataforma)
      t.timestamps

      t.check_constraint "activo IN (0,1)", name: "usuarios_activo_bool"
      t.check_constraint "plataforma IN (0,1)", name: "usuarios_plataforma_bool"
    end
  end
end
