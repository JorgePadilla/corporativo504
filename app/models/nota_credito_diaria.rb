# Vista v_notas_credito_diarias: notas de crédito 06 emitidas por empresa, tienda y fecha de Honduras. Solo lectura.
class NotaCreditoDiaria < ApplicationRecord
  include NotaCreditoDiaria::Reporte

  self.table_name = "v_notas_credito_diarias"
  self.primary_key = nil

  acts_as_tenant :empresa

  belongs_to :tienda

  attribute :fecha, :date

  def readonly? = true
end
