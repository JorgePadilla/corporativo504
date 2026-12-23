# Mes contable de la empresa: abierto o cerrado. Nada se contabiliza en un mes cerrado (trigger partidas_contabilizar).
# Cerrarlo (Contabilidad::CierreMes) numera las partidas del mes y guarda el cuadre (conciliacion); reabrirlo es del admin,
# con motivo (reabierto_at, reabierto_por, motivo_reapertura).
class PeriodoContable < ApplicationRecord
  acts_as_tenant :empresa

  belongs_to :cerrado_por, class_name: "Usuario", optional: true
  belongs_to :reabierto_por, class_name: "Usuario", optional: true

  enum :estado, { abierto: "abierto", cerrado: "cerrado" }, prefix: :estado, validate: true

  validates :anio, numericality: { only_integer: true, greater_than: 1999 }
  validates :mes, inclusion: { in: 1..12 }

  before_validation :poner_fechas

  scope :en_orden, -> { order(:anio, :mes) }

  def self.de(fecha) = find_by(anio: fecha.year, mes: fecha.month)

  # El mes de la fecha, creándolo abierto si no existe (la empresa tiene contabilidad desde un mes anterior).
  def self.para!(fecha)
    de(fecha) || create!(anio: fecha.year, mes: fecha.month)
  rescue ActiveRecord::RecordNotUnique
    de(fecha)
  end

  def nombre = I18n.l(fecha_inicio, format: "%B de %Y").upcase_first
  def incluye?(fecha) = fecha.between?(fecha_inicio, fecha_fin)

  private
    def poner_fechas
      return unless anio && mes && mes.between?(1, 12)

      self.fecha_inicio = Date.new(anio, mes, 1)
      self.fecha_fin = fecha_inicio.end_of_month
    end
end
