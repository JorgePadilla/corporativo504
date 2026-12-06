class CreateProductos < ActiveRecord::Migration[8.1]
  def change
    create_table :productos do |t|
      t.references :empresa, null: false, foreign_key: true, index: false
      t.string :codigo, null: false                      # SKU o código de barras
      t.string :nombre, null: false
      t.string :categoria
      t.string :unidad, null: false, default: "UND"
      t.integer :precio_centavos, null: false             # con ISV incluido
      t.integer :costo_centavos, null: false, default: 0  # costo promedio
      t.string :tipo_isv, null: false, default: "g15"
      t.integer :stock_minimo_milesimas, null: false, default: 0
      t.boolean :activo, null: false, default: true
      t.timestamps

      t.index [ :empresa_id, :codigo ], unique: true
      t.index [ :empresa_id, :nombre ], name: "idx_productos_nombre"
      t.check_constraint "precio_centavos >= 0", name: "productos_precio_no_negativo"
      t.check_constraint "costo_centavos >= 0", name: "productos_costo_no_negativo"
      t.check_constraint "tipo_isv IN ('g15','g18','exento')", name: "productos_tipo_isv"
      t.check_constraint "activo IN (0,1)", name: "productos_activo_bool"
    end
  end
end
