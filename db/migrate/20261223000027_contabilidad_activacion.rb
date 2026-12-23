# Módulo de contabilidad, fase 0: activación por empresa y rol contador (docs/DECISIONES.md, 23 de diciembre de 2026).
# - empresas.contabilidad_desde: primer día del mes desde el que se contabiliza (NULL = la empresa no tiene el módulo).
#   contabilidad_pausada_at: el súper admin pausó el módulo; los libros quedan en solo lectura (nunca se borra nada).
# - membresias.rol: agrega 'contador' (solo amplía el CHECK: la versión anterior nunca escribe ese valor).
# - bitacora_plataforma: qué hizo un usuario plataforma sobre una empresa (activar o pausar la contabilidad, ...).
#   Dato de la plataforma: no es tenant.
# - pagos.recibo_id: el pago de la factura que salió de un recibo (Ventas::FacturarRecibo). Es permanente: el recibo
#   puede volver a pendiente (se anuló la factura) y recibos.factura_id se limpia, pero la contabilidad necesita saber
#   que esa factura no trajo dinero nuevo.
class ContabilidadActivacion < ActiveRecord::Migration[8.1]
  def up
    add_column :empresas, :contabilidad_desde, :date
    add_column :empresas, :contabilidad_pausada_at, :datetime
    add_check_constraint :empresas, "contabilidad_desde IS NULL OR strftime('%d', contabilidad_desde) = '01'",
                         name: "empresas_contabilidad_desde_dia_1"

    remove_check_constraint :membresias, name: "membresias_rol"
    add_check_constraint :membresias, "rol IN ('admin','supervisor','cajero','bodeguero','contador')", name: "membresias_rol"

    create_table :bitacora_plataforma do |t|
      t.references :usuario, null: false, foreign_key: true
      t.references :empresa, foreign_key: true, index: false # el índice compuesto de abajo lo cubre
      t.string :accion, null: false
      t.json :detalle, null: false, default: {}
      t.string :ip_address
      t.datetime :created_at, null: false

      t.check_constraint "json_valid(detalle)", name: "bitacora_plataforma_detalle_json"
    end
    add_index :bitacora_plataforma, %i[empresa_id created_at]

    add_reference :pagos, :recibo, foreign_key: true, index: true
    execute <<~SQL.squish
      UPDATE pagos SET recibo_id = (SELECT recibos.id FROM recibos WHERE recibos.factura_id = pagos.factura_id)
      WHERE EXISTS (SELECT 1 FROM recibos WHERE recibos.factura_id = pagos.factura_id)
    SQL
  end

  def down
    remove_reference :pagos, :recibo, foreign_key: true, index: true
    drop_table :bitacora_plataforma
    remove_check_constraint :membresias, name: "membresias_rol"
    add_check_constraint :membresias, "rol IN ('admin','supervisor','cajero','bodeguero')", name: "membresias_rol"
    remove_check_constraint :empresas, name: "empresas_contabilidad_desde_dia_1"
    remove_column :empresas, :contabilidad_pausada_at
    remove_column :empresas, :contabilidad_desde
  end
end
