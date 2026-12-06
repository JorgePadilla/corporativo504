class CreateBodegasYCajas < ActiveRecord::Migration[8.1]
  def change
    create_table :bodegas do |t|
      t.references :empresa, null: false, foreign_key: true
      t.references :tienda, null: false, foreign_key: true
      t.string :nombre, null: false
      t.boolean :activa, null: false, default: true
      t.timestamps

      t.check_constraint "activa IN (0,1)", name: "bodegas_activa_bool"
    end

    create_table :cajas do |t|
      t.references :empresa, null: false, foreign_key: true
      t.references :tienda, null: false, foreign_key: true, index: false
      t.references :bodega, null: false, foreign_key: true # de dónde descuenta stock la venta
      t.string :nombre, null: false
      t.string :punto_emision, null: false, default: "001" # código asignado por el SAR
      t.boolean :activa, null: false, default: true
      t.timestamps

      t.index [ :tienda_id, :punto_emision ], unique: true
      t.check_constraint "length(punto_emision) = 3", name: "cajas_punto_emision_3"
      t.check_constraint "activa IN (0,1)", name: "cajas_activa_bool"
    end
  end
end
