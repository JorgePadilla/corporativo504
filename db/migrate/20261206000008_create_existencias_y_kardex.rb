class CreateExistenciasYKardex < ActiveRecord::Migration[8.1]
  def change
    # Stock actual por bodega; se actualiza en la misma transacción que el movimiento
    # (Inventario::Kardex.registrar!). Lleva id propio y empresa_id (acts_as_tenant).
    create_table :existencias do |t|
      t.references :empresa, null: false, foreign_key: true
      t.references :bodega, null: false, foreign_key: true, index: false
      t.references :producto, null: false, foreign_key: true
      t.integer :cantidad_milesimas, null: false, default: 0 # puede ser negativa (venta sin stock, con aviso)
      t.timestamps

      t.index [ :bodega_id, :producto_id ], unique: true
    end

    # Kardex. cantidad_milesimas con signo: + entra, - sale.
    create_table :movimientos_inventario do |t|
      t.references :empresa, null: false, foreign_key: true
      t.references :bodega, null: false, foreign_key: true
      t.references :producto, null: false, foreign_key: true, index: false
      t.string :tipo, null: false
      t.integer :cantidad_milesimas, null: false
      t.integer :costo_unit_centavos, null: false, default: 0
      t.string :referencia                      # # factura, # compra, # traslado
      t.string :proveedor                       # compras: texto libre, sin tabla de proveedores
      t.text :nota
      t.references :usuario, foreign_key: true
      t.timestamps

      t.index [ :producto_id, :created_at ], name: "idx_kardex"
      t.check_constraint "tipo IN ('compra','venta','ajuste','traslado_salida','traslado_entrada','devolucion','anulacion')",
                         name: "movimientos_inventario_tipo"
      t.check_constraint <<~SQL.squish, name: "movimientos_inventario_signo"
        (tipo IN ('compra','traslado_entrada','devolucion') AND cantidad_milesimas > 0)
        OR (tipo IN ('venta','traslado_salida') AND cantidad_milesimas < 0)
        OR (tipo IN ('ajuste','anulacion') AND cantidad_milesimas <> 0)
      SQL
      t.check_constraint "costo_unit_centavos >= 0", name: "movimientos_inventario_costo_no_negativo"
    end
  end
end
