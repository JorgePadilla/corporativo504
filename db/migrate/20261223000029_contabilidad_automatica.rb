# Módulo de contabilidad, fase 2: partidas automáticas, cuadre y cierre de mes (docs/DECISIONES.md, 23 de diciembre de
# 2026). Solo agrega: nada existente cambia.
#
# - partidas_kardex: qué partida contabilizó cada movimiento del kardex y por cuánto (cantidad × costo, redondeo medio
#   hacia arriba), con la tienda de su bodega. Un movimiento se contabiliza una sola vez (índice único). partida_id NULL:
#   el movimiento no mueve la contabilidad (traslado entre bodegas de la misma tienda). Así el cuadre de inventario es
#   exacto: el Mayor de Inventario por tienda = apertura + suma de estas filas, y el kardex sin fila es lo pendiente.
#   No cambian ni se borran (triggers).
# - empresas.contabilidad_barrido_at: última vez que corrió el barrido (Contabilidad::Barrido), para el panel.
# - periodos_contables: quién reabrió el mes, cuándo y por qué (solo el admin reabre, con motivo).
# - movimientos_inventario (empresa_id, referencia): el barrido busca el kardex de cada documento por su número.
class ContabilidadAutomatica < ActiveRecord::Migration[8.1]
  def up
    create_table :partidas_kardex do |t|
      t.references :empresa, null: false, foreign_key: true, index: false
      t.references :partida, foreign_key: { to_table: :partidas }
      t.references :movimiento_inventario, null: false, foreign_key: { to_table: :movimientos_inventario }, index: false
      t.references :tienda, null: false, foreign_key: { to_table: :tiendas }, index: false
      t.integer :valor_centavos, null: false
      t.datetime :created_at, null: false

      t.index :movimiento_inventario_id, unique: true
      t.index %i[empresa_id tienda_id]
    end

    add_column :empresas, :contabilidad_barrido_at, :datetime

    add_column :periodos_contables, :reabierto_at, :datetime
    add_reference :periodos_contables, :reabierto_por, foreign_key: { to_table: :usuarios }
    add_column :periodos_contables, :motivo_reapertura, :string

    add_index :movimientos_inventario, %i[empresa_id referencia], name: "idx_kardex_referencia"

    TRIGGERS.each_value { |sql| execute sql }
  end

  def down
    TRIGGERS.each_key { |nombre| execute "DROP TRIGGER IF EXISTS #{nombre}" }
    remove_index :movimientos_inventario, name: "idx_kardex_referencia"
    remove_column :periodos_contables, :motivo_reapertura
    remove_reference :periodos_contables, :reabierto_por, foreign_key: { to_table: :usuarios }
    remove_column :periodos_contables, :reabierto_at
    remove_column :empresas, :contabilidad_barrido_at
    drop_table :partidas_kardex
  end

  TRIGGERS = {
    partidas_kardex_inmutables: <<~SQL,
      CREATE TRIGGER partidas_kardex_inmutables BEFORE UPDATE ON partidas_kardex
      BEGIN SELECT RAISE(ABORT, 'partidas_kardex: el movimiento ya se contabilizó, no se modifica'); END
    SQL
    partidas_kardex_no_se_borran: <<~SQL
      CREATE TRIGGER partidas_kardex_no_se_borran BEFORE DELETE ON partidas_kardex
      WHEN (SELECT estado FROM partidas WHERE id = OLD.partida_id) = 'contabilizada' OR OLD.partida_id IS NULL
      BEGIN SELECT RAISE(ABORT, 'partidas_kardex: el movimiento ya se contabilizó, no se borra'); END
    SQL
  }.freeze
end
