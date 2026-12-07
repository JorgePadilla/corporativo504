# Consola de super admin (docs/DECISIONES.md, 7 y 9 de diciembre de 2026): suscripción manual por empresa con sus pagos
# (USD), la implementación pactada con sus abonos (lempiras), bitácora de "entrar como soporte" y último acceso. Son datos de la plataforma: no llevan
# acts_as_tenant. Solo agrega: compatible con la versión anterior.
class PlataformaSuscripcionesSoporte < ActiveRecord::Migration[8.1]
  def change
    create_table :suscripciones do |t|
      t.references :empresa, null: false, foreign_key: true, index: { unique: true }
      t.date :prueba_hasta
      t.date :pagado_hasta
      t.integer :monto_mensual_centavos, null: false, default: 0 # USD
      t.integer :ciclo_meses, null: false, default: 1
      t.boolean :suspendida_manual, null: false, default: false
      t.text :notas
      t.integer :implementacion_centavos, null: false, default: 0 # lempiras: el pago único de implementación pactado
      t.text :implementacion_notas
      t.timestamps
      t.check_constraint "implementacion_centavos >= 0", name: "suscripciones_implementacion_no_negativa"
      t.check_constraint "monto_mensual_centavos >= 0", name: "suscripciones_monto_no_negativo"
      t.check_constraint "ciclo_meses IN (1, 12)", name: "suscripciones_ciclo"
      t.check_constraint "suspendida_manual IN (0,1)", name: "suscripciones_suspendida_bool"
    end

    create_table :pagos_suscripcion do |t|
      t.references :suscripcion, null: false, foreign_key: { to_table: :suscripciones }
      t.references :empresa, null: false, foreign_key: true
      t.references :registrado_por, foreign_key: { to_table: :usuarios }
      t.integer :monto_centavos, null: false # USD
      t.date :pagado_el, null: false
      t.integer :meses, null: false
      t.string :metodo, null: false
      t.string :referencia
      t.text :nota
      t.timestamps
      t.check_constraint "monto_centavos > 0", name: "pagos_suscripcion_monto_positivo"
      t.check_constraint "meses BETWEEN 1 AND 24", name: "pagos_suscripcion_meses"
      t.check_constraint "metodo IN ('transferencia','deposito','efectivo','otro')", name: "pagos_suscripcion_metodo"
    end

    create_table :pagos_implementacion do |t|
      t.references :suscripcion, null: false, foreign_key: { to_table: :suscripciones }
      t.references :empresa, null: false, foreign_key: true
      t.references :registrado_por, foreign_key: { to_table: :usuarios }
      t.integer :monto_centavos, null: false # lempiras
      t.date :pagado_el, null: false
      t.string :metodo, null: false
      t.string :referencia
      t.text :nota
      t.timestamps
      t.check_constraint "monto_centavos > 0", name: "pagos_implementacion_monto_positivo"
      t.check_constraint "metodo IN ('transferencia','deposito','efectivo','otro')", name: "pagos_implementacion_metodo"
    end

    create_table :accesos_soporte do |t|
      t.references :usuario, null: false, foreign_key: true
      t.references :empresa, null: false, foreign_key: true
      t.string :motivo, null: false
      t.datetime :inicio_at, null: false
      t.datetime :fin_at
      t.string :ip_address
      t.timestamps
    end

    add_column :usuarios, :ultimo_acceso_at, :datetime
  end
end
