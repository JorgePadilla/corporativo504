# Vista v_ventas_diarias: facturas 01 emitidas por empresa, tienda y fecha de Honduras. Solo lectura.
class VentaDiaria < ApplicationRecord
  include VentaDiaria::Reporte

  self.table_name = "v_ventas_diarias"
  self.primary_key = nil

  acts_as_tenant :empresa

  belongs_to :tienda

  attribute :fecha, :date

  def readonly? = true
end
