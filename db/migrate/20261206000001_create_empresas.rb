# Tenant. Datos del emisor que exige el Art. 10 num. 1 (se imprimen en la factura).
class CreateEmpresas < ActiveRecord::Migration[8.1]
  def change
    create_table :empresas do |t|
      t.string :razon_social, null: false
      t.string :nombre_comercial
      t.string :rtn, index: { unique: true }   # obligatorio para facturar
      t.string :direccion                       # casa matriz
      t.string :telefono
      t.string :email                           # el notificado al SAR
      t.boolean :activa, null: false, default: true
      t.timestamps

      t.check_constraint "rtn IS NULL OR length(rtn) = 14", name: "empresas_rtn_14"
      t.check_constraint "activa IN (0,1)", name: "empresas_activa_bool"
    end
  end
end
