# monto_centavos = lo aplicado al documento (siempre > 0). En una nota de crédito (06) es lo
# devuelto. efectivo_recibido_centavos y vuelto_centavos: solo efectivo, los dos o ninguno,
# y recibido = monto + vuelto (CHECK pagos_efectivo_y_vuelto).
class Pago < ApplicationRecord
  include Pago::Cobro

  acts_as_tenant :empresa

  belongs_to :factura

  enum :forma, { efectivo: "efectivo", tarjeta: "tarjeta", transferencia: "transferencia", credito: "credito" },
       prefix: :forma, validate: true

  validates :monto_centavos, numericality: { only_integer: true, greater_than: 0 }
  validate :efectivo_y_vuelto_cuadran

  private
    def efectivo_y_vuelto_cuadran
      return if efectivo_recibido_centavos.nil? && vuelto_centavos.nil?

      if !forma_efectivo? || efectivo_recibido_centavos.nil? || vuelto_centavos.nil? || vuelto_centavos.negative? ||
         efectivo_recibido_centavos != monto_centavos.to_i + vuelto_centavos
        errors.add(:vuelto_centavos, :invalid)
      end
    end
end
