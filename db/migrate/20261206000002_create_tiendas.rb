class CreateTiendas < ActiveRecord::Migration[8.1]
  def change
    create_table :tiendas do |t|
      t.references :empresa, null: false, foreign_key: true
      t.string :nombre, null: false
      t.string :establecimiento, null: false, default: "000" # código asignado por el SAR
      t.string :direccion                                    # del establecimiento (Art. 10 num. 1)
      t.string :telefono
      t.string :plan, null: false, default: "basico"
      t.json :modulos, null: false, default: {}               # {"inventario":true,...}
      t.boolean :activa, null: false, default: true
      t.timestamps

      t.index [ :empresa_id, :establecimiento ], unique: true
      t.check_constraint "length(establecimiento) = 3", name: "tiendas_establecimiento_3"
      t.check_constraint "plan IN ('basico','pro','total')", name: "tiendas_plan"
      t.check_constraint "json_valid(modulos)", name: "tiendas_modulos_json"
      t.check_constraint "activa IN (0,1)", name: "tiendas_activa_bool"
    end
  end
end
