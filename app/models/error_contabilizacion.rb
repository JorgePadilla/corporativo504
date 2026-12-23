# Origen que no se pudo contabilizar (fase 2: Contabilidad::Barrido). Se reintenta en cada barrido; mientras haya uno
# abierto el mes no se cierra.
class ErrorContabilizacion < ApplicationRecord
  acts_as_tenant :empresa

  scope :abiertos, -> { where(resuelto_at: nil) }

  # Anota (o suma un intento a) el error de un origen.
  def self.anotar!(origen_type:, origen_id:, evento:, mensaje:)
    error = find_or_initialize_by(origen_type:, origen_id:, evento:)
    error.intentos = error.new_record? ? 1 : error.intentos + 1
    error.update!(mensaje: mensaje.to_s.truncate(500), resuelto_at: nil)
    error
  end

  def self.resolver!(origen_type:, origen_id:, evento:)
    where(origen_type:, origen_id:, evento:, resuelto_at: nil).update_all(resuelto_at: Time.current, updated_at: Time.current)
  end
end
