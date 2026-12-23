# Módulo de contabilidad, fase 4: bancos (docs/DECISIONES.md, 24 de diciembre de 2026). Solo agrega tablas.
#
# - cuentas_bancarias: cada cuenta del banco es una subcuenta de "Bancos" (110103) en el catálogo.
# - movimientos_bancarios: lo que entra o sale del banco y no viene del POS: depósito del efectivo de la caja, liquidación
#   de tarjetas (neto + comisión contra "Tarjetas por liquidar"), transferencias recibidas, abonos, cargos y retiros.
#   Cada uno lleva su partida en la misma transacción (origen MovimientoBancario). No se borran: se anulan (partida
#   espejo). Un depósito desde un turno abierto deja además la salida de la gaveta (movimiento_caja_id).
# - conciliaciones_bancarias: saldo del estado de cuenta a una fecha contra el saldo en libros, con los movimientos que
#   el banco aún no refleja (en tránsito). Cerrada solo si la diferencia es cero.
class CreateBancos < ActiveRecord::Migration[8.1]
  TIPOS = %w[deposito_caja liquidacion_tarjetas transferencia_recibida abono cargo retiro].freeze

  def up
    create_table :cuentas_bancarias do |t|
      t.references :empresa, null: false, foreign_key: true, index: false
      t.string :banco, null: false
      t.string :numero, null: false
      t.string :nombre, null: false
      t.references :cuenta_contable, null: false, foreign_key: { to_table: :cuentas_contables }, index: false
      t.boolean :activa, null: false, default: true
      t.timestamps

      t.index %i[empresa_id cuenta_contable_id], unique: true
      t.index %i[empresa_id banco numero], unique: true
      t.check_constraint "activa IN (0,1)", name: "cuentas_bancarias_activa_bool"
      t.check_constraint "length(banco) BETWEEN 1 AND 80 AND length(numero) BETWEEN 1 AND 40", name: "cuentas_bancarias_textos"
    end

    create_table :conciliaciones_bancarias do |t|
      t.references :empresa, null: false, foreign_key: true, index: false
      t.references :cuenta_bancaria, null: false, foreign_key: { to_table: :cuentas_bancarias }, index: false
      t.date :fecha_corte, null: false
      t.integer :saldo_estado_cuenta_centavos, null: false
      t.integer :saldo_libros_centavos, null: false, default: 0
      t.integer :en_transito_centavos, null: false, default: 0
      t.text :notas
      t.datetime :cerrada_at
      t.references :usuario, foreign_key: true
      t.timestamps

      t.index %i[cuenta_bancaria_id fecha_corte], unique: true
      t.index %i[empresa_id fecha_corte]
    end

    create_table :movimientos_bancarios do |t|
      t.references :empresa, null: false, foreign_key: true, index: false
      t.references :cuenta_bancaria, null: false, foreign_key: { to_table: :cuentas_bancarias }, index: false
      t.string :tipo, null: false
      t.date :fecha, null: false
      t.integer :monto_centavos, null: false
      t.integer :comision_centavos, null: false, default: 0
      t.string :referencia
      t.string :descripcion, null: false
      t.references :cuenta_contrapartida, foreign_key: { to_table: :cuentas_contables }
      t.references :tienda, foreign_key: true
      t.references :sesion_caja, foreign_key: { to_table: :sesiones_caja }
      t.references :movimiento_caja, foreign_key: { to_table: :movimientos_caja }, index: { unique: true }
      t.references :conciliacion_bancaria, foreign_key: { to_table: :conciliaciones_bancarias }
      t.references :usuario, foreign_key: true
      t.datetime :anulado_at
      t.string :motivo_anulacion
      t.timestamps

      t.index %i[empresa_id cuenta_bancaria_id fecha], name: "idx_movimientos_bancarios_cuenta"
      t.check_constraint "tipo IN (#{TIPOS.map { |x| "'#{x}'" }.join(",")})", name: "movimientos_bancarios_tipo"
      t.check_constraint "monto_centavos > 0 AND comision_centavos >= 0", name: "movimientos_bancarios_montos"
      t.check_constraint "comision_centavos = 0 OR tipo = 'liquidacion_tarjetas'", name: "movimientos_bancarios_comision"
      t.check_constraint "tipo NOT IN ('transferencia_recibida','abono','cargo','retiro') OR cuenta_contrapartida_id IS NOT NULL",
                         name: "movimientos_bancarios_contrapartida"
      t.check_constraint "tipo <> 'deposito_caja' OR tienda_id IS NOT NULL", name: "movimientos_bancarios_deposito_tienda"
      t.check_constraint "(anulado_at IS NULL) = (motivo_anulacion IS NULL)", name: "movimientos_bancarios_anulacion"
      t.check_constraint "length(descripcion) BETWEEN 1 AND 300", name: "movimientos_bancarios_descripcion"
    end

    TRIGGERS.each_value { |sql| execute sql }
  end

  def down
    TRIGGERS.each_key { |nombre| execute "DROP TRIGGER IF EXISTS #{nombre}" }
    drop_table :movimientos_bancarios
    drop_table :conciliaciones_bancarias
    drop_table :cuentas_bancarias
  end

  TRIGGERS = {
    # Lo registrado no cambia: solo se concilia (conciliacion_bancaria_id) o se anula (una vez).
    movimientos_bancarios_inmutables: <<~SQL,
      CREATE TRIGGER movimientos_bancarios_inmutables BEFORE UPDATE ON movimientos_bancarios
      WHEN NEW.empresa_id <> OLD.empresa_id OR NEW.cuenta_bancaria_id <> OLD.cuenta_bancaria_id OR NEW.tipo <> OLD.tipo
        OR NEW.fecha <> OLD.fecha OR NEW.monto_centavos <> OLD.monto_centavos OR NEW.comision_centavos <> OLD.comision_centavos
        OR NEW.cuenta_contrapartida_id IS NOT OLD.cuenta_contrapartida_id OR NEW.tienda_id IS NOT OLD.tienda_id
        OR NEW.sesion_caja_id IS NOT OLD.sesion_caja_id OR NEW.movimiento_caja_id IS NOT OLD.movimiento_caja_id
        OR (OLD.anulado_at IS NOT NULL AND NEW.anulado_at IS NOT OLD.anulado_at)
      BEGIN SELECT RAISE(ABORT, 'movimiento bancario: registrado no se modifica (anúlelo)'); END
    SQL
    movimientos_bancarios_no_se_borran: <<~SQL
      CREATE TRIGGER movimientos_bancarios_no_se_borran BEFORE DELETE ON movimientos_bancarios
      BEGIN SELECT RAISE(ABORT, 'movimiento bancario: no se borra (anúlelo)'); END
    SQL
  }.freeze
end
