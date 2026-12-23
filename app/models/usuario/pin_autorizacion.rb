# PIN de autorización (docs/DECISIONES.md, 22 de diciembre de 2026): un admin o supervisor lo escribe en la caja de
# otro para autorizar un descuento que pasa del límite (Ventas::LimiteDescuento). Lo pone cada quien en "Mi PIN".
#
#   usuario.update(pin: "4821", pin_confirmation: "4821")   # 4 a 6 dígitos (bcrypt en usuarios.pin_digest)
#   usuario.verificar_pin("4821")   # => :ok | :incorrecto | :bloqueado | :sin_pin
#
# PIN_INTENTOS intentos fallidos seguidos lo bloquean PIN_BLOQUEO; uno correcto reinicia la cuenta. Cada intento se
# guarda al momento (fuera de la transacción del cobro: si el cobro se rechaza, el intento fallido sigue contado).
module Usuario::PinAutorizacion
  extend ActiveSupport::Concern

  FORMATO_PIN = /\A\d{4,6}\z/
  PIN_INTENTOS = 5
  PIN_BLOQUEO = 15.minutes

  included do
    has_secure_password :pin, validations: false

    validates :pin, format: { with: FORMATO_PIN, message: "debe tener de 4 a 6 dígitos" }, allow_nil: true
    validates :pin, confirmation: true, allow_nil: true
  end

  def pin? = pin_digest.present?

  def pin_bloqueado?(ahora = Time.current) = pin_bloqueado_hasta.present? && pin_bloqueado_hasta > ahora

  def verificar_pin(pin)
    return :sin_pin unless pin?

    with_lock do
      next :bloqueado if pin_bloqueado?

      if pin.to_s.match?(FORMATO_PIN) && authenticate_pin(pin.to_s)
        update_columns(pin_intentos_fallidos: 0, pin_bloqueado_hasta: nil) if pin_intentos_fallidos.positive? || pin_bloqueado_hasta
        :ok
      else
        intentos = pin_intentos_fallidos + 1
        bloqueo = intentos >= PIN_INTENTOS ? PIN_BLOQUEO.from_now : nil
        update_columns(pin_intentos_fallidos: bloqueo ? 0 : intentos, pin_bloqueado_hasta: bloqueo)
        bloqueo ? :bloqueado : :incorrecto
      end
    end
  end
end
