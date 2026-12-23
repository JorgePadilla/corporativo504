# Módulo de contabilidad, fase 6: cuentas por cobrar (docs/DECISIONES.md, 24 de diciembre de 2026). Solo agrega tablas.
#
# - cuentas_por_cobrar: una por factura al crédito desde el inicio de la contabilidad (la crea el barrido) y las que se
#   debían al inicio (origen apertura, las registra el contador, contra Ajustes de apertura). El saldo se calcula: monto −
#   abonos − notas de crédito al crédito − la factura anulada. No cambian ni se borran; la de apertura se anula.
# - abonos_cliente: cobros de una cuenta por cobrar, por caja (con el turno si entra a una gaveta abierta) o banco. Se
#   contabilizan al registrarlos; no se borran (el de banco se anula con partida espejo).
class CreateCuentasPorCobrar < ActiveRecord::Migration[8.1]
  def up
    create_table :cuentas_por_cobrar do |t|
      t.references :empresa, null: false, foreign_key: true, index: false
      t.references :factura, foreign_key: true, index: false
      t.references :cliente, foreign_key: true
      t.string :cliente_nombre, null: false
      t.references :tienda, foreign_key: true
      t.date :fecha, null: false
      t.date :vencimiento, null: false
      t.integer :monto_centavos, null: false
      t.string :origen, null: false
      t.string :descripcion
      t.references :usuario, foreign_key: true
      t.datetime :anulada_at
      t.string :motivo_anulacion
      t.timestamps

      t.index :factura_id, unique: true, where: "factura_id IS NOT NULL AND anulada_at IS NULL", name: "idx_cuentas_por_cobrar_factura"
      t.index %i[empresa_id fecha]
      t.check_constraint "monto_centavos > 0", name: "cuentas_por_cobrar_monto"
      t.check_constraint "origen IN ('venta','apertura')", name: "cuentas_por_cobrar_origen"
      t.check_constraint "origen <> 'venta' OR factura_id IS NOT NULL", name: "cuentas_por_cobrar_venta_factura"
      t.check_constraint "vencimiento >= fecha", name: "cuentas_por_cobrar_vencimiento"
      t.check_constraint "(anulada_at IS NULL) = (motivo_anulacion IS NULL) AND (anulada_at IS NULL OR origen = 'apertura')",
                         name: "cuentas_por_cobrar_anulacion"
    end

    create_table :abonos_cliente do |t|
      t.references :empresa, null: false, foreign_key: true, index: false
      t.references :cuenta_por_cobrar, null: false, foreign_key: { to_table: :cuentas_por_cobrar }
      t.date :fecha, null: false
      t.integer :monto_centavos, null: false
      t.string :medio, null: false
      t.references :cuenta_bancaria, foreign_key: { to_table: :cuentas_bancarias }
      t.references :tienda, foreign_key: true
      t.references :sesion_caja, foreign_key: { to_table: :sesiones_caja }
      t.references :movimiento_caja, foreign_key: { to_table: :movimientos_caja }, index: { unique: true }
      t.string :referencia
      t.references :usuario, foreign_key: true
      t.datetime :anulado_at
      t.string :motivo_anulacion
      t.timestamps

      t.index %i[empresa_id fecha]
      t.check_constraint "monto_centavos > 0", name: "abonos_cliente_monto"
      t.check_constraint "medio IN ('caja','banco')", name: "abonos_cliente_medio"
      t.check_constraint "medio <> 'banco' OR cuenta_bancaria_id IS NOT NULL", name: "abonos_cliente_banco"
      t.check_constraint "medio <> 'caja' OR tienda_id IS NOT NULL", name: "abonos_cliente_tienda"
      t.check_constraint "(anulado_at IS NULL) = (motivo_anulacion IS NULL)", name: "abonos_cliente_anulacion"
    end

    TRIGGERS.each_value { |sql| execute sql }
  end

  def down
    TRIGGERS.each_key { |nombre| execute "DROP TRIGGER IF EXISTS #{nombre}" }
    drop_table :abonos_cliente
    drop_table :cuentas_por_cobrar
  end

  def self.cambia(columnas) = (columnas.map { |c| "NEW.#{c} IS NOT OLD.#{c}" }).join(" OR ")

  CUENTA = %w[empresa_id factura_id cliente_id cliente_nombre tienda_id fecha vencimiento monto_centavos origen].freeze
  ABONO = %w[empresa_id cuenta_por_cobrar_id fecha monto_centavos medio cuenta_bancaria_id tienda_id sesion_caja_id movimiento_caja_id].freeze

  TRIGGERS = {
    cuentas_por_cobrar_inmutables: <<~SQL,
      CREATE TRIGGER cuentas_por_cobrar_inmutables BEFORE UPDATE ON cuentas_por_cobrar
      WHEN #{cambia(CUENTA)} OR (OLD.anulada_at IS NOT NULL AND NEW.anulada_at IS NOT OLD.anulada_at)
      BEGIN SELECT RAISE(ABORT, 'cuenta por cobrar: registrada no se modifica'); END
    SQL
    cuentas_por_cobrar_no_se_borran: <<~SQL,
      CREATE TRIGGER cuentas_por_cobrar_no_se_borran BEFORE DELETE ON cuentas_por_cobrar
      BEGIN SELECT RAISE(ABORT, 'cuenta por cobrar: no se borra'); END
    SQL
    abonos_cliente_inmutables: <<~SQL,
      CREATE TRIGGER abonos_cliente_inmutables BEFORE UPDATE ON abonos_cliente
      WHEN #{cambia(ABONO)} OR (OLD.anulado_at IS NOT NULL AND NEW.anulado_at IS NOT OLD.anulado_at)
      BEGIN SELECT RAISE(ABORT, 'abono de cliente: registrado no se modifica (anúlelo)'); END
    SQL
    abonos_cliente_no_se_borran: <<~SQL
      CREATE TRIGGER abonos_cliente_no_se_borran BEFORE DELETE ON abonos_cliente
      BEGIN SELECT RAISE(ABORT, 'abono de cliente: no se borra (anúlelo)'); END
    SQL
  }.freeze
end
