class CreateFacturas < ActiveRecord::Migration[8.1]
  def change
    create_table :facturas do |t|
      t.references :empresa, null: false, foreign_key: true, index: false
      t.references :tienda, null: false, foreign_key: true, index: false
      t.references :sesion_caja, null: false, foreign_key: { to_table: :sesiones_caja }, index: false
      t.references :cai_rango, null: false, foreign_key: true
      t.string :tipo_documento, null: false, default: "01"
      t.string :numero, null: false                     # 000-001-01-00000001
      # Adquirente (Art. 11 num. 1-2 y Art. 10 num. 8)
      t.references :cliente, foreign_key: true
      t.string :cliente_nombre, null: false, default: "CONSUMIDOR FINAL"
      t.string :cliente_rtn
      t.string :cliente_identidad                       # consumidor final en ventas de más de L 10,000
      t.string :orden_compra_exenta                     # solo exonerados
      t.string :constancia_exonerado
      t.string :registro_sag
      # Desglose por tratamiento y tarifa (Art. 11 num. 1 g-i, l)
      t.integer :subtotal_exento_centavos, null: false, default: 0
      t.integer :subtotal_exonerado_centavos, null: false, default: 0
      t.integer :subtotal_g15_centavos, null: false, default: 0
      t.integer :subtotal_g18_centavos, null: false, default: 0
      t.integer :isv15_centavos, null: false, default: 0
      t.integer :isv18_centavos, null: false, default: 0
      t.integer :descuento_centavos, null: false, default: 0 # el impreso en el resumen: sin ISV (Invoice#discount)
      t.integer :total_centavos, null: false
      # Notas de crédito y débito: documento al que se aplican (Arts. 26 y 28).
      # NULL si la nota referencia un documento fuera del sistema (queda en documento.reference).
      t.references :factura_referencia, foreign_key: { to_table: :facturas }
      t.string :motivo
      # Anulación (Art. 41): se conserva el número
      t.string :estado, null: false, default: "emitida"
      t.datetime :anulada_at
      t.string :motivo_anulacion
      t.references :usuario, null: false, foreign_key: true
      # Foto de Invoicehn::Invoice#to_h: lo que devuelve el store de invoicehn (find(c).to_h == lo guardado).
      t.json :documento, null: false
      t.timestamps

      t.index [ :empresa_id, :numero ], unique: true
      t.index [ :tienda_id, :created_at ], name: "idx_facturas_tienda_fecha"
      t.index :sesion_caja_id, name: "idx_facturas_sesion"
      t.check_constraint "tipo_documento IN ('01','06','07')", name: "facturas_tipo_documento"
      t.check_constraint "length(numero) = 19", name: "facturas_numero_19"
      t.check_constraint "estado IN ('emitida','anulada')", name: "facturas_estado"
      t.check_constraint "estado = 'emitida' OR (anulada_at IS NOT NULL AND motivo_anulacion IS NOT NULL)",
                         name: "facturas_anulacion_completa"
      t.check_constraint "json_valid(documento)", name: "facturas_documento_json"
    end

    create_table :factura_items do |t|
      t.references :empresa, null: false, foreign_key: true
      t.references :factura, null: false, foreign_key: { on_delete: :cascade }, index: { name: "idx_items_factura" }
      # NULL solo para líneas sin producto del catálogo (p. ej. las del contrato de invoicehn).
      t.references :producto, foreign_key: true
      t.string :descripcion, null: false
      t.integer :cantidad_milesimas, null: false
      t.integer :precio_unit_centavos, null: false       # con ISV incluido
      t.integer :descuento_centavos, null: false, default: 0 # con ISV incluido, como en el detalle
      t.integer :costo_unit_centavos, null: false, default: 0
      t.string :tipo_isv, null: false
      t.integer :total_centavos, null: false             # con ISV, después del descuento
      t.timestamps

      t.check_constraint "tipo_isv IN ('g15','g18','exento','exonerado')", name: "factura_items_tipo_isv"
      t.check_constraint "cantidad_milesimas > 0", name: "factura_items_cantidad_positiva"
    end

    # monto_centavos = lo aplicado al documento, siempre positivo. En una nota de crédito (06)
    # es lo devuelto al cliente. efectivo_recibido/vuelto: solo efectivo, los dos o ninguno.
    create_table :pagos do |t|
      t.references :empresa, null: false, foreign_key: true
      t.references :factura, null: false, foreign_key: { on_delete: :cascade }, index: { name: "idx_pagos_factura" }
      t.string :forma, null: false
      t.integer :monto_centavos, null: false
      t.integer :efectivo_recibido_centavos
      t.integer :vuelto_centavos
      t.string :referencia
      t.timestamps

      t.check_constraint "forma IN ('efectivo','tarjeta','transferencia','credito')", name: "pagos_forma"
      t.check_constraint "monto_centavos > 0", name: "pagos_monto_positivo"
      t.check_constraint <<~SQL.squish, name: "pagos_efectivo_y_vuelto"
        (efectivo_recibido_centavos IS NULL AND vuelto_centavos IS NULL)
        OR (forma = 'efectivo' AND efectivo_recibido_centavos IS NOT NULL AND vuelto_centavos IS NOT NULL
            AND vuelto_centavos >= 0 AND efectivo_recibido_centavos = monto_centavos + vuelto_centavos)
      SQL
    end
  end
end
