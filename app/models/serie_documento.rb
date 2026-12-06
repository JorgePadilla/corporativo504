# Contador por caja y tipo de documento. Se lee y avanza dentro de la transacción que guarda el documento.
class SerieDocumento < ApplicationRecord
  include SerieDocumento::Numeracion

  self.table_name = "series_documento"

  acts_as_tenant :empresa

  belongs_to :caja

  enum :tipo_documento, CaiRango::TIPOS_DOCUMENTO, validate: true

  validates :caja_id, uniqueness: { scope: :tipo_documento }
  validates :ultimo_numero, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
end
