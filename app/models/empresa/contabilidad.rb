# Módulo de contabilidad (docs/DECISIONES.md, 23 de diciembre de 2026). Se activa por empresa, no por tienda: los libros
# (Diario, Mayor) son uno por RTN. Lo activa y lo pausa el súper admin (Plataforma::ContabilidadesController).
#
#   empresa.contabilidad_desde      primer día del mes desde el que se contabiliza (nil = sin el módulo)
#   empresa.contabilidad_visible?   tiene el módulo (activo o pausado): los libros se ven
#   empresa.contabilidad_activa?    activo y sin pausa: se registra y contabiliza
module Empresa::Contabilidad
  extend ActiveSupport::Concern

  included do
    validate :contabilidad_desde_primer_dia_del_mes
  end

  def contabilidad_visible? = contabilidad_desde.present?
  def contabilidad_activa? = contabilidad_visible? && contabilidad_pausada_at.nil?
  def contabilidad_pausada? = contabilidad_visible? && contabilidad_pausada_at.present?

  private
    def contabilidad_desde_primer_dia_del_mes
      return if contabilidad_desde.nil? || contabilidad_desde.day == 1

      errors.add(:contabilidad_desde, "debe ser el primer día de un mes")
    end
end
