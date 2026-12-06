# Un usuario puede estar en varias empresas, con un rol en cada una.
# La empresa activa se guarda en sesiones_usuario y se verifica contra esta tabla en cada request.
class CreateMembresias < ActiveRecord::Migration[8.1]
  def change
    create_table :membresias do |t|
      t.references :usuario, null: false, foreign_key: true, index: false
      t.references :empresa, null: false, foreign_key: true
      t.string :rol, null: false
      t.references :tienda, foreign_key: true # NULL = todas las tiendas de la empresa
      t.boolean :activa, null: false, default: true
      t.timestamps

      t.index [ :usuario_id, :empresa_id ], unique: true
      t.check_constraint "rol IN ('admin','supervisor','cajero','bodeguero')", name: "membresias_rol"
      t.check_constraint "activa IN (0,1)", name: "membresias_activa_bool"
    end
  end
end
