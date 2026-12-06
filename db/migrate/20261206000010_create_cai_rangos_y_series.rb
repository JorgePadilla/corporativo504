class CreateCaiRangosYSeries < ActiveRecord::Migration[8.1]
  def change
    # Autorizaciones del SAR: una por caja (punto de emisión) y tipo de documento (Art. 59).
    # Un rango nuevo puede continuar la numeración del anterior; no se borra el viejo.
    create_table :cai_rangos do |t|
      t.references :empresa, null: false, foreign_key: true
      t.references :caja, null: false, foreign_key: true, index: false
      t.string :cai, null: false                       # se guarda e imprime tal cual
      t.string :tipo_documento, null: false, default: "01"
      t.integer :rango_inicial, null: false
      t.integer :rango_final, null: false
      t.date :fecha_limite, null: false                # máximo 1 año
      t.boolean :activo, null: false, default: true
      t.timestamps

      t.index [ :caja_id, :tipo_documento ], name: "idx_cai_caja"
      t.check_constraint "tipo_documento IN ('01','06','07')", name: "cai_rangos_tipo_documento"
      t.check_constraint "rango_inicial >= 1 AND rango_final >= rango_inicial", name: "cai_rangos_rango"
      t.check_constraint "activo IN (0,1)", name: "cai_rangos_activo_bool"
    end

    # Contador por caja y tipo de documento (el identificador NNN-NNN-TT de invoicehn).
    # Se lee y avanza dentro de la misma transacción que guarda la factura.
    create_table :series_documento do |t|
      t.references :empresa, null: false, foreign_key: true
      t.references :caja, null: false, foreign_key: true, index: false
      t.string :tipo_documento, null: false
      t.integer :ultimo_numero, null: false, default: 0 # último correlativo consumido
      t.timestamps

      t.index [ :caja_id, :tipo_documento ], unique: true
      t.check_constraint "tipo_documento IN ('01','06','07')", name: "series_documento_tipo_documento"
      t.check_constraint "ultimo_numero >= 0", name: "series_documento_ultimo_numero"
    end
  end
end
