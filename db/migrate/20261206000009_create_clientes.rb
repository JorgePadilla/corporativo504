class CreateClientes < ActiveRecord::Migration[8.1]
  def change
    create_table :clientes do |t|
      t.references :empresa, null: false, foreign_key: true
      t.string :tipo, null: false, default: "contribuyente"
      t.string :nombre, null: false
      t.string :rtn
      t.string :constancia_exonerado # Registro de Exonerados (Art. 10 num. 8)
      t.string :registro_sag         # registro de la SAG (Art. 10 num. 8)
      t.string :telefono
      t.string :email
      t.timestamps

      t.index [ :empresa_id, :rtn ], unique: true, where: "rtn IS NOT NULL"
      t.check_constraint "tipo IN ('contribuyente','exonerado')", name: "clientes_tipo"
      t.check_constraint "rtn IS NULL OR length(rtn) = 14", name: "clientes_rtn_14"
    end
  end
end
