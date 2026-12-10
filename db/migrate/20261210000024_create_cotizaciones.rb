# Cotizaciones / proformas previas a la venta (sin validez fiscal: no consumen CAI, no mueven kardex ni caja).
# Al confirmarse la compra en caja se convierten en Factura (01) y quedan enlazadas por factura_id.
class CreateCotizaciones < ActiveRecord::Migration[8.1]
  def change
    create_table :cotizaciones do |t|
      t.references :empresa, null: false, foreign_key: true, index: false
      t.references :tienda, null: false, foreign_key: true, index: false
      t.references :caja, foreign_key: true
      t.references :usuario, null: false, foreign_key: true
      t.references :cliente, foreign_key: true
      t.references :factura, foreign_key: true, index: false
      t.integer :numero, null: false
      t.string :estado, null: false, default: "abierta"
      t.string :cliente_nombre, null: false, default: "CONSUMIDOR FINAL"
      t.string :cliente_rtn
      t.string :cliente_identidad
      t.date :vence_el, null: false
      t.integer :subtotal_exento_centavos, null: false, default: 0
      t.integer :subtotal_exonerado_centavos, null: false, default: 0
      t.integer :subtotal_g15_centavos, null: false, default: 0
      t.integer :subtotal_g18_centavos, null: false, default: 0
      t.integer :isv15_centavos, null: false, default: 0
      t.integer :isv18_centavos, null: false, default: 0
      t.integer :descuento_centavos, null: false, default: 0
      t.integer :total_centavos, null: false
      t.text :notas
      t.datetime :facturada_at
      t.datetime :cancelada_at
      t.timestamps

      t.index %i[empresa_id numero], unique: true
      t.index %i[tienda_id estado created_at], name: "idx_cotizaciones_tienda_estado_fecha"
      t.index :factura_id, unique: true, where: "factura_id IS NOT NULL", name: "idx_cotizaciones_factura_unica"
      t.check_constraint "numero > 0", name: "cotizaciones_numero_positivo"
      t.check_constraint "estado IN ('abierta','facturada','cancelada')", name: "cotizaciones_estado"
      t.check_constraint "cliente_rtn IS NULL OR length(cliente_rtn) = 14", name: "cotizaciones_rtn_14"
      t.check_constraint "cliente_identidad IS NULL OR length(cliente_identidad) = 13", name: "cotizaciones_identidad_13"
      t.check_constraint "total_centavos > 0", name: "cotizaciones_total_positivo"
      t.check_constraint <<~SQL.squish, name: "cotizaciones_montos_no_negativos"
        subtotal_exento_centavos >= 0 AND subtotal_exonerado_centavos >= 0
        AND subtotal_g15_centavos >= 0 AND subtotal_g18_centavos >= 0
        AND isv15_centavos >= 0 AND isv18_centavos >= 0 AND descuento_centavos >= 0
      SQL
      t.check_constraint <<~SQL.squish, name: "cotizaciones_transicion_consistente"
        (estado = 'abierta' AND factura_id IS NULL AND facturada_at IS NULL AND cancelada_at IS NULL)
        OR (estado = 'facturada' AND factura_id IS NOT NULL AND facturada_at IS NOT NULL AND cancelada_at IS NULL)
        OR (estado = 'cancelada' AND factura_id IS NULL AND facturada_at IS NULL AND cancelada_at IS NOT NULL)
      SQL
    end

    create_table :cotizacion_items do |t|
      t.references :empresa, null: false, foreign_key: true
      t.references :cotizacion, null: false, foreign_key: { to_table: :cotizaciones, on_delete: :cascade },
                   index: { name: "idx_items_cotizacion" }
      t.references :producto, null: false, foreign_key: true
      t.string :descripcion, null: false
      t.string :unidad, null: false, default: "UND"
      t.string :tipo_isv, null: false
      t.integer :cantidad_milesimas, null: false
      t.integer :precio_unit_centavos, null: false
      t.integer :descuento_centavos, null: false, default: 0
      t.integer :total_centavos, null: false
      t.timestamps

      t.check_constraint "tipo_isv IN ('g15','g18','exento')", name: "cotizacion_items_tipo_isv"
      t.check_constraint "cantidad_milesimas > 0", name: "cotizacion_items_cantidad_positiva"
      t.check_constraint "precio_unit_centavos >= 0 AND descuento_centavos >= 0 AND total_centavos >= 0",
                         name: "cotizacion_items_montos_no_negativos"
    end
  end
end
