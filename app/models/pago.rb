# monto_centavos = lo aplicado al documento (siempre > 0). En una nota de crédito (06) es lo
# devuelto. efectivo_recibido_centavos y vuelto_centavos: solo efectivo, los dos o ninguno,
# y recibido = monto + vuelto (CHECK pagos_efectivo_y_vuelto).
#
# token_cobro: idempotencia del cobro. La pantalla de venta manda un token por carga (SecureRandom) y el pago
# de esa venta lo guarda; un segundo envío con el mismo token devuelve la misma factura (Ventas::Cobrar).
# Opcional (nil en pagos sin pantalla, p. ej. el de una nota de crédito); único por empresa
# (índice parcial idx_pagos_token_cobro). Formato: 16 a 64 letras, dígitos, "-" o "_".
class Pago < ApplicationRecord
  include Pago::Cobro

  FORMATO_TOKEN_COBRO = /\A[A-Za-z0-9_-]{16,64}\z/

  acts_as_tenant :empresa

  belongs_to :factura
  belongs_to :recibo, optional: true # pago de la factura que salió de un recibo (Ventas::FacturarRecibo)

  enum :forma, { efectivo: "efectivo", tarjeta: "tarjeta", transferencia: "transferencia", credito: "credito" },
       prefix: :forma, validate: true

  normalizes :token_cobro, with: ->(token) { token.strip.presence }

  validates :monto_centavos, numericality: { only_integer: true, greater_than: 0 }
  validates :token_cobro, format: { with: FORMATO_TOKEN_COBRO }, allow_nil: true # único: el índice (RecordNotUnique)
  validate :efectivo_y_vuelto_cuadran

  # Token de cobro limpio: nil si viene vacío; ArgumentError si no tiene el formato (error de programación:
  # el controlador solo pasa lo que FORMATO_TOKEN_COBRO acepta).
  def self.normalizar_token_cobro(token)
    token = token.to_s.strip.presence
    return if token.nil?
    raise ArgumentError, "token_cobro no válido: #{token.truncate(20).inspect}" unless token.match?(FORMATO_TOKEN_COBRO)

    token
  end

  private
    def efectivo_y_vuelto_cuadran
      return if efectivo_recibido_centavos.nil? && vuelto_centavos.nil?

      if !forma_efectivo? || efectivo_recibido_centavos.nil? || vuelto_centavos.nil? || vuelto_centavos.negative? ||
         efectivo_recibido_centavos != monto_centavos.to_i + vuelto_centavos
        errors.add(:vuelto_centavos, :invalid)
      end
    end
end
