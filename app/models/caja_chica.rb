# Caja chica de una tienda: un fondo fijo (por ejemplo L 1,000) aparte del efectivo de ventas. Los gastos lo bajan y las
# reposiciones lo suben; una reposición sacada de la caja de ventas queda además como salida del turno (movimiento_caja).
class CajaChica < ApplicationRecord
  self.table_name = "cajas_chicas"

  acts_as_tenant :empresa

  belongs_to :tienda
  has_many :movimientos, class_name: "MovimientoCajaChica", dependent: :restrict_with_error

  validates :fondo_centavos, numericality: { only_integer: true, greater_than: 0 }
  validates :tienda_id, uniqueness: true
  valida_booleano :activa
  validate :fondo_fijo_con_contabilidad, on: :update

  # fondo − gastos + reposiciones ± ajustes (el ajuste guarda su signo).
  def saldo_centavos
    gastos, entradas = movimientos.group(:tipo).sum(:monto_centavos).values_at("gasto", "reposicion")
    fondo_centavos - gastos.to_i + entradas.to_i + movimientos.where(tipo: "ajuste").sum(:monto_centavos)
  end

  private
    # Con la contabilidad de la empresa el fondo no se cambia a mano (no dejaría rastro en los libros): se registra un
    # ajuste o una reposición, que sí llevan su partida (Contabilidad::Fuentes::MovimientoDeCajaChica).
    def fondo_fijo_con_contabilidad
      return unless fondo_centavos_changed? && empresa&.contabilidad_visible?

      errors.add(:fondo_centavos, "no se cambia con la contabilidad activa: registre un ajuste o una reposición")
    end
end
