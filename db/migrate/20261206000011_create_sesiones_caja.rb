class CreateSesionesCaja < ActiveRecord::Migration[8.1]
  def change
    create_table :sesiones_caja do |t|
      t.references :empresa, null: false, foreign_key: true
      t.references :caja, null: false, foreign_key: true, index: false
      t.references :usuario, null: false, foreign_key: true
      t.datetime :abierta_at, null: false, default: -> { "CURRENT_TIMESTAMP" }
      t.integer :fondo_inicial_centavos, null: false, default: 0
      t.datetime :cerrada_at
      t.integer :efectivo_contado_centavos
      t.integer :efectivo_esperado_centavos
      t.integer :diferencia_centavos                 # + sobrante / - faltante
      t.references :supervisor, foreign_key: { to_table: :usuarios }
      t.text :notas
      t.timestamps

      t.index :caja_id
      # Solo una sesión abierta por caja
      t.index :caja_id, unique: true, where: "cerrada_at IS NULL", name: "una_sesion_abierta"
      t.check_constraint "fondo_inicial_centavos >= 0", name: "sesiones_caja_fondo_no_negativo"
    end

    create_table :movimientos_caja do |t|
      t.references :empresa, null: false, foreign_key: true
      t.references :sesion_caja, null: false, foreign_key: { to_table: :sesiones_caja }
      t.string :tipo, null: false
      t.integer :monto_centavos, null: false
      t.string :motivo, null: false
      t.references :usuario, null: false, foreign_key: true
      t.timestamps

      t.check_constraint "tipo IN ('entrada','salida')", name: "movimientos_caja_tipo"
      t.check_constraint "monto_centavos > 0", name: "movimientos_caja_monto_positivo"
    end
  end
end
