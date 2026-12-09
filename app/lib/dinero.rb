# Dinero en centavos INTEGER (nunca float). Formato de Honduras: "L 1,234.56".
#
#   Dinero.lempiras(8550)      # => "L 85.50"
#   Dinero.lempiras(-1200)     # => "-L 12.00"
#   Dinero.lempiras(nil)       # => "—"
#
# En vistas: helper lempiras(centavos) (DineroHelper) o MoneyComponent.
#
# Texto en lempiras (lo que escribe la persona) → centavos, sin pasar por Float:
#
#   Dinero.parse("1,234.50")   # => 123450   (coma = separador de miles, solo en grupos de 3)
#   Dinero.parse("L 85.5")     # => 8550     ("L", "L." o "l" al inicio, opcional)
#   Dinero.parse(".50")        # => 50
#   Dinero.parse("12.300")     # => 1230     (los decimales de más se aceptan solo si son ceros: no se redondea)
#   Dinero.parse("")           # => nil      (también nil y "L" solo)
#   Dinero.parse("1,5")        # Dinero::Error motivo :formato    (la coma no es decimal)
#   Dinero.parse("1.234")      # Dinero::Error motivo :decimales  (máximo 2 decimales)
#   Dinero.parse("-5")         # Dinero::Error motivo :negativo
#   Dinero.parse("1,000,000,000.01") # Dinero::Error motivo :maximo (tope L 1,000,000,000.00)
#   Dinero.parse("5", maximo: nil)   # sin tope: quien llama aplica uno propio más bajo (Inventario::Limites)
#   Dinero.parse(85.5)         # TypeError: solo texto (un Integer sería ambiguo: ¿lempiras o centavos?)
#
# Dinero::Error es un ArgumentError con un mensaje en español para mostrar al usuario y `motivo`
# (:formato, :negativo, :decimales o :maximo) para quien quiera su propio mensaje (Pos::Monto).
# Gramática (después de quitar espacios a los lados y la "L"): la de Cantidad.parse sin límite de decimales:
#   -?  ( [1-9]\d{0,2}(,\d{3})+  |  \d+  |  nada )  ( .\d+ )?      con al menos un dígito
module Dinero
  # Tope de un monto escrito: L 1,000,000,000.00. Más es un error de dedo (o el escáner en el campo equivocado)
  # y las sumas dejarían de caber en un INTEGER de 8 bytes.
  MAXIMO_CENTAVOS = 100_000_000_000
  FORMATO = /\A(-)?([1-9]\d{0,2}(?:,\d{3})+|\d+|)(?:\.(\d+))?\z/
  PREFIJO = /\AL\.?\s*/i
  TEXTO_EN_MENSAJE = 20 # caracteres del texto que se repiten en el mensaje (los avisos viajan en la cookie)

  class Error < ArgumentError
    MOTIVOS = %i[formato negativo decimales maximo].freeze

    attr_reader :motivo

    def initialize(mensaje, motivo:)
      raise ArgumentError, "motivo desconocido: #{motivo.inspect}" unless MOTIVOS.include?(motivo)

      @motivo = motivo
      super(mensaje)
    end
  end

  module_function

  def lempiras(centavos, vacio: "—") = con_moneda("L", centavos, vacio)

  # dolares(7595) => "US$ 75.95". Solo para la consola plataforma (mensualidad de las suscripciones, en USD).
  def dolares(centavos, vacio: "—") = con_moneda("US$", centavos, vacio)

  def con_moneda(simbolo, centavos, vacio)
    return vacio if centavos.nil?
    raise TypeError, "centavos debe ser Integer, no #{centavos.class}" unless centavos.is_a?(Integer)

    signo = centavos.negative? ? "-" : ""
    enteros, fraccion = centavos.abs.divmod(100)
    "#{signo}#{simbolo} #{enteros.to_s.reverse.scan(/\d{1,3}/).join(",").reverse}.#{format("%02d", fraccion)}"
  end

  def parse(texto, maximo: MAXIMO_CENTAVOS)
    return nil if texto.nil?
    raise TypeError, "Dinero.parse recibe texto en lempiras, no #{texto.class}" unless texto.is_a?(String)

    limpio = texto.strip.sub(PREFIJO, "")
    return nil if limpio.empty?

    coincidencia = FORMATO.match(limpio)
    unless coincidencia && limpio.match?(/\d/)
      raise Error.new("Monto no válido: #{citar(texto)} (escriba un monto como 500 o 1,250.50; los centavos van " \
                      "con punto y la coma solo separa miles)", motivo: :formato)
    end

    signo, enteros, decimales = coincidencia.captures
    decimales = decimales.to_s
    if decimales.length > 2 && decimales[2..].match?(/[^0]/)
      raise Error.new("El monto lleva máximo 2 decimales: #{citar(texto)}", motivo: :decimales)
    end

    centavos = enteros.delete(",").to_i * 100 + decimales[0, 2].ljust(2, "0").to_i
    raise Error.new("El monto no puede ser negativo: #{citar(texto)}", motivo: :negativo) if signo && centavos.positive?
    if maximo && centavos > maximo
      raise Error.new("El monto pasa del máximo de #{lempiras(maximo)}", motivo: :maximo)
    end

    centavos
  end

  def citar(texto) = texto.strip.truncate(TEXTO_EN_MENSAJE).inspect
  private_class_method :citar, :con_moneda
end
