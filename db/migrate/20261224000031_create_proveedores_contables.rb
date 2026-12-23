# Módulo de contabilidad, fase 5: documentos de proveedores (compras con ISV y gastos operativos), cuentas por pagar y
# borrador de la declaración del ISV (docs/DECISIONES.md, 24 de diciembre de 2026). Solo agrega tablas.
#
# - documentos_proveedor: la factura (o recibo, planilla...) de un proveedor: compra de inventario o gasto (agua, luz,
#   alquiler...). Solo la factura con CAI da crédito fiscal (las demás no llevan ISV, CHECK). Contado o crédito. Se
#   contabiliza al registrarla; no se modifica ni se borra: se anula (sin pagos) con una partida espejo. de_apertura:
#   lo que se debía al inicio de la contabilidad (contra "Ajustes de apertura").
# - documento_proveedor_compras: qué compras del bodeguero (compras) cubre una factura de compra (una compra, una sola
#   factura vigente: índice único mientras no se libere al anular la factura).
# - pagos_proveedor: abonos a un documento, por caja (con el turno si sale de la gaveta), banco o caja chica.
# - declaraciones_isv: el borrador del ISV del mes guardado como presentado (débito − crédito − saldo a favor); el saldo
#   a favor pasa al mes siguiente.
class CreateProveedoresContables < ActiveRecord::Migration[8.1]
  def up
    create_table :documentos_proveedor do |t|
      t.references :empresa, null: false, foreign_key: true, index: false
      t.references :proveedor, foreign_key: true
      t.string :proveedor_nombre, null: false
      t.string :rtn
      t.string :cai
      t.string :numero
      t.date :fecha_documento, null: false
      t.date :fecha_vencimiento
      t.string :tipo, null: false
      t.string :comprobante, null: false, default: "factura_cai"
      t.references :categoria_gasto, foreign_key: { to_table: :categorias_gasto }
      t.references :tienda, foreign_key: true
      t.integer :subtotal_exento_centavos, null: false, default: 0
      t.integer :subtotal_g15_centavos, null: false, default: 0
      t.integer :subtotal_g18_centavos, null: false, default: 0
      t.integer :isv15_centavos, null: false, default: 0
      t.integer :isv18_centavos, null: false, default: 0
      t.integer :total_centavos, null: false
      t.string :condicion, null: false, default: "contado"
      t.string :descripcion
      t.boolean :de_apertura, null: false, default: false
      t.references :usuario, foreign_key: true
      t.datetime :anulado_at
      t.string :motivo_anulacion
      t.timestamps

      t.index %i[empresa_id fecha_documento]
      t.index %i[empresa_id rtn numero], unique: true, where: "comprobante = 'factura_cai' AND anulado_at IS NULL",
                                         name: "idx_documentos_proveedor_factura"
      t.check_constraint "tipo IN ('compra_inventario','gasto')", name: "documentos_proveedor_tipo"
      t.check_constraint "comprobante IN ('factura_cai','recibo','planilla','otro')", name: "documentos_proveedor_comprobante"
      t.check_constraint "condicion IN ('contado','credito')", name: "documentos_proveedor_condicion"
      t.check_constraint "subtotal_exento_centavos >= 0 AND subtotal_g15_centavos >= 0 AND subtotal_g18_centavos >= 0 " \
                         "AND isv15_centavos >= 0 AND isv18_centavos >= 0 AND total_centavos > 0", name: "documentos_proveedor_montos"
      t.check_constraint "total_centavos = subtotal_exento_centavos + subtotal_g15_centavos + subtotal_g18_centavos + " \
                         "isv15_centavos + isv18_centavos", name: "documentos_proveedor_total"
      t.check_constraint "comprobante = 'factura_cai' OR (isv15_centavos = 0 AND isv18_centavos = 0)",
                         name: "documentos_proveedor_isv_solo_con_cai"
      t.check_constraint "comprobante <> 'factura_cai' OR (rtn IS NOT NULL AND cai IS NOT NULL AND numero IS NOT NULL)",
                         name: "documentos_proveedor_factura_completa"
      t.check_constraint "tipo <> 'gasto' OR categoria_gasto_id IS NOT NULL", name: "documentos_proveedor_categoria"
      t.check_constraint "rtn IS NULL OR (length(rtn) = 14 AND rtn NOT GLOB '*[^0-9]*')", name: "documentos_proveedor_rtn"
      t.check_constraint "fecha_vencimiento IS NULL OR fecha_vencimiento >= fecha_documento", name: "documentos_proveedor_vencimiento"
      t.check_constraint "(anulado_at IS NULL) = (motivo_anulacion IS NULL)", name: "documentos_proveedor_anulacion"
      t.check_constraint "de_apertura IN (0,1)", name: "documentos_proveedor_apertura_bool"
    end

    create_table :documento_proveedor_compras do |t|
      t.references :empresa, null: false, foreign_key: true, index: false
      t.references :documento_proveedor, null: false, foreign_key: { to_table: :documentos_proveedor }
      t.references :compra, null: false, foreign_key: true, index: false
      t.integer :valor_centavos, null: false
      t.datetime :liberado_at
      t.timestamps

      t.index :compra_id, unique: true, where: "liberado_at IS NULL", name: "idx_documento_proveedor_compras_vigente"
      t.check_constraint "valor_centavos >= 0", name: "documento_proveedor_compras_valor"
    end

    create_table :pagos_proveedor do |t|
      t.references :empresa, null: false, foreign_key: true, index: false
      t.references :documento_proveedor, null: false, foreign_key: { to_table: :documentos_proveedor }
      t.date :fecha, null: false
      t.integer :monto_centavos, null: false
      t.string :medio, null: false
      t.references :cuenta_bancaria, foreign_key: { to_table: :cuentas_bancarias }
      t.references :tienda, foreign_key: true
      t.references :sesion_caja, foreign_key: { to_table: :sesiones_caja }
      t.references :movimiento_caja, foreign_key: { to_table: :movimientos_caja }, index: { unique: true }
      t.references :movimiento_caja_chica, foreign_key: { to_table: :movimientos_caja_chica }, index: { unique: true }
      t.string :referencia
      t.references :usuario, foreign_key: true
      t.datetime :anulado_at
      t.string :motivo_anulacion
      t.timestamps

      t.index %i[empresa_id fecha]
      t.check_constraint "monto_centavos > 0", name: "pagos_proveedor_monto"
      t.check_constraint "medio IN ('caja','banco','caja_chica')", name: "pagos_proveedor_medio"
      t.check_constraint "medio <> 'banco' OR cuenta_bancaria_id IS NOT NULL", name: "pagos_proveedor_banco"
      t.check_constraint "medio NOT IN ('caja','caja_chica') OR tienda_id IS NOT NULL", name: "pagos_proveedor_tienda"
      t.check_constraint "medio <> 'caja_chica' OR movimiento_caja_chica_id IS NOT NULL", name: "pagos_proveedor_caja_chica"
      t.check_constraint "(anulado_at IS NULL) = (motivo_anulacion IS NULL)", name: "pagos_proveedor_anulacion"
    end

    create_table :declaraciones_isv do |t|
      t.references :empresa, null: false, foreign_key: true, index: false
      t.integer :anio, null: false
      t.integer :mes, null: false
      t.integer :debito_15_centavos, null: false, default: 0
      t.integer :debito_18_centavos, null: false, default: 0
      t.integer :credito_centavos, null: false, default: 0
      t.integer :saldo_favor_anterior_centavos, null: false, default: 0
      t.integer :resultado_centavos, null: false, default: 0
      t.json :detalle, null: false, default: {}
      t.datetime :presentada_at, null: false
      t.references :usuario, foreign_key: true
      t.timestamps

      t.index %i[empresa_id anio mes], unique: true
      t.check_constraint "mes BETWEEN 1 AND 12", name: "declaraciones_isv_mes"
      t.check_constraint "json_valid(detalle)", name: "declaraciones_isv_detalle_json"
    end

    TRIGGERS.each_value { |sql| execute sql }
  end

  def down
    TRIGGERS.each_key { |nombre| execute "DROP TRIGGER IF EXISTS #{nombre}" }
    drop_table :declaraciones_isv
    drop_table :pagos_proveedor
    drop_table :documento_proveedor_compras
    drop_table :documentos_proveedor
  end

  INMUTABLES_DOCUMENTO = %w[empresa_id proveedor_id proveedor_nombre rtn cai numero fecha_documento fecha_vencimiento tipo
                            comprobante categoria_gasto_id tienda_id subtotal_exento_centavos subtotal_g15_centavos
                            subtotal_g18_centavos isv15_centavos isv18_centavos total_centavos condicion de_apertura].freeze
  INMUTABLES_PAGO = %w[empresa_id documento_proveedor_id fecha monto_centavos medio cuenta_bancaria_id tienda_id sesion_caja_id
                       movimiento_caja_id movimiento_caja_chica_id].freeze

  def self.cambia(columnas) = (columnas.map { |c| "NEW.#{c} IS NOT OLD.#{c}" } + [ "(OLD.anulado_at IS NOT NULL AND NEW.anulado_at IS NOT OLD.anulado_at)" ]).join(" OR ")

  TRIGGERS = {
    documentos_proveedor_inmutables: <<~SQL,
      CREATE TRIGGER documentos_proveedor_inmutables BEFORE UPDATE ON documentos_proveedor
      WHEN #{cambia(INMUTABLES_DOCUMENTO)}
      BEGIN SELECT RAISE(ABORT, 'documento de proveedor: registrado no se modifica (anúlelo)'); END
    SQL
    documentos_proveedor_no_se_borran: <<~SQL,
      CREATE TRIGGER documentos_proveedor_no_se_borran BEFORE DELETE ON documentos_proveedor
      BEGIN SELECT RAISE(ABORT, 'documento de proveedor: no se borra (anúlelo)'); END
    SQL
    pagos_proveedor_inmutables: <<~SQL,
      CREATE TRIGGER pagos_proveedor_inmutables BEFORE UPDATE ON pagos_proveedor
      WHEN #{cambia(INMUTABLES_PAGO)}
      BEGIN SELECT RAISE(ABORT, 'pago a proveedor: registrado no se modifica (anúlelo)'); END
    SQL
    pagos_proveedor_no_se_borran: <<~SQL,
      CREATE TRIGGER pagos_proveedor_no_se_borran BEFORE DELETE ON pagos_proveedor
      BEGIN SELECT RAISE(ABORT, 'pago a proveedor: no se borra (anúlelo)'); END
    SQL
    declaraciones_isv_inmutables: <<~SQL,
      CREATE TRIGGER declaraciones_isv_inmutables BEFORE UPDATE ON declaraciones_isv
      BEGIN SELECT RAISE(ABORT, 'declaración de ISV: presentada no se modifica'); END
    SQL
    declaraciones_isv_no_se_borran: <<~SQL
      CREATE TRIGGER declaraciones_isv_no_se_borran BEFORE DELETE ON declaraciones_isv
      BEGIN SELECT RAISE(ABORT, 'declaración de ISV: presentada no se borra'); END
    SQL
  }.freeze
end
