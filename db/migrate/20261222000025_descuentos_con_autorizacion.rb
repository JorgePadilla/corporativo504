# Límite de descuento por margen con autorización por PIN (docs/DECISIONES.md, 22 de diciembre de 2026).
# - empresas.descuento_libre_pct: % de la ganancia de la línea que cualquiera que vende puede descontar sin autorización.
#   NULL = regla apagada (el descuento va de 0 al valor de la línea, como antes).
# - usuarios.pin_*: PIN de 4 a 6 dígitos (bcrypt) con el que un admin o supervisor autoriza en la caja de otro;
#   se bloquea unos minutos tras varios intentos fallidos.
# - autorizaciones_descuento: quién autorizó el descuento de una factura (la factura es un documento fiscal y no
#   se modifica después de emitida: la autorización va en su propia tabla, una por factura).
class DescuentosConAutorizacion < ActiveRecord::Migration[8.1]
  def change
    add_column :empresas, :descuento_libre_pct, :integer
    add_check_constraint :empresas, "descuento_libre_pct IS NULL OR (descuento_libre_pct BETWEEN 0 AND 100)",
                         name: "empresas_descuento_libre_pct"

    add_column :usuarios, :pin_digest, :string
    add_column :usuarios, :pin_intentos_fallidos, :integer, null: false, default: 0
    add_column :usuarios, :pin_bloqueado_hasta, :datetime
    add_check_constraint :usuarios, "pin_intentos_fallidos >= 0", name: "usuarios_pin_intentos_no_negativos"

    create_table :autorizaciones_descuento do |t|
      t.references :empresa, null: false, foreign_key: true
      t.references :factura, null: false, foreign_key: true, index: { unique: true }
      t.references :autorizado_por, null: false, foreign_key: { to_table: :usuarios }
      t.references :usuario, null: false, foreign_key: true # quien cobró
      t.integer :porcentaje, null: false # descuento_libre_pct vigente al cobrar
      t.timestamps

      t.check_constraint "porcentaje BETWEEN 0 AND 100", name: "autorizaciones_descuento_porcentaje"
    end
  end
end
