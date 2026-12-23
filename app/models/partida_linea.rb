# Línea de una partida: una cuenta de movimiento con su debe o su haber (nunca los dos, CHECK
# partida_lineas_debe_o_haber), y la tienda como centro de costo. En los formularios se escribe en lempiras
# (debe / haber, texto) y se guarda en centavos.
class PartidaLinea < ApplicationRecord
  acts_as_tenant :empresa

  belongs_to :partida, inverse_of: :lineas
  belongs_to :cuenta_contable
  belongs_to :tienda, optional: true
  belongs_to :cliente, optional: true
  belongs_to :proveedor, optional: true

  validates :debe_centavos, :haber_centavos, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :descripcion, length: { maximum: 200 }
  validate :debe_o_haber
  validate :cuenta_de_movimiento

  # Texto en lempiras del formulario ("1,250.00"). Un texto inválido deja el error para la validación.
  def debe = lempiras_texto(debe_centavos)
  def haber = lempiras_texto(haber_centavos)
  def debe=(texto)
    asignar_texto(:debe, texto)
  end

  def haber=(texto)
    asignar_texto(:haber, texto)
  end

  def monto = debe_centavos.positive? ? debe_centavos : haber_centavos
  def lado = debe_centavos.positive? ? :debe : :haber

  private
    def lempiras_texto(centavos) = centavos.to_i.zero? ? "" : Reportes::Formato.decimal(centavos)

    def asignar_texto(lado, texto)
      @errores_de_texto&.delete(lado)
      send(:"#{lado}_centavos=", Dinero.parse(texto.to_s) || 0)
    rescue Dinero::Error => error
      (@errores_de_texto ||= {})[lado] = error.message
    end

    def debe_o_haber
      @errores_de_texto&.each { |lado, mensaje| errors.add(lado, mensaje) }
      return if debe_centavos.to_i.positive? ^ haber_centavos.to_i.positive?

      errors.add(:base, "Cada línea lleva un monto en el debe o en el haber (no los dos).")
    end

    def cuenta_de_movimiento
      return if cuenta_contable.nil?
      return if cuenta_contable.acepta_movimiento? && cuenta_contable.activa?

      errors.add(:cuenta_contable, "#{cuenta_contable.etiqueta} no acepta movimientos")
    end
end
