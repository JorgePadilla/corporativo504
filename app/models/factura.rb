# Factura (01), Nota de Crédito (06) o Nota de Débito (07). documento = Invoicehn::Invoice#to_h.
# Se crea solo por la emisión de invoicehn (Factura::Emision) y se inserta completa (con documento).
# Es un documento fiscal:
#   - nunca se borra (destroy/delete fallan; tampoco arrastra sus items ni pagos): anular = estado.
#   - ya guardada no cambia, salvo la anulación: estado emitida → anulada, anulada_at y motivo_anulacion.
#     Una anulada ya no cambia.
#   - su tienda es la de la caja de su sesión.
class Factura < ApplicationRecord
  include Factura::Emision

  # Al anular cambian estado, fecha y motivo, y `documento` pasa a la forma ANULADA de invoicehn (Art. 41).
  CAMPOS_ANULACION = %w[estado anulada_at motivo_anulacion documento].freeze

  acts_as_tenant :empresa

  before_destroy :impedir_borrado, prepend: true # antes que los dependent de items y pagos

  belongs_to :tienda
  belongs_to :sesion_caja
  belongs_to :cai_rango
  belongs_to :cliente, optional: true
  belongs_to :usuario
  belongs_to :factura_referencia, class_name: "Factura", optional: true
  has_many :notas, class_name: "Factura", foreign_key: :factura_referencia_id, dependent: :restrict_with_error
  has_many :items, class_name: "FacturaItem", dependent: :restrict_with_exception
  has_many :pagos, dependent: :restrict_with_exception

  enum :tipo_documento, CaiRango::TIPOS_DOCUMENTO, validate: true
  enum :estado, { emitida: "emitida", anulada: "anulada" }, validate: true

  validates :numero, format: { with: /\A\d{3}-\d{3}-\d{2}-\d{8}\z/ }
  validates_uniqueness_to_tenant :numero
  validates :total_centavos, numericality: { only_integer: true }
  validates :documento, presence: true
  validates :anulada_at, :motivo_anulacion, presence: true, if: :anulada?
  validate :tienda_de_la_caja, on: :create # tienda y sesión no cambian después (no estorba a la anulación)
  validate :documento_inmutable, on: :update

  def isv_centavos = isv15_centavos + isv18_centavos

  def delete = raise(ActiveRecord::ReadOnlyRecord, "Una factura no se borra; se anula")

  # Solo para el store de invoicehn (`delete_document`): deshace una emisión que no llegó a completarse
  # (el asiento contable falló dentro de la misma transacción) y la limpieza de sus pruebas de contrato.
  # Nunca para "borrar" una factura emitida: esa se anula.
  def revertir_emision!
    self.class.transaction(requires_new: true) do
      FacturaItem.where(factura_id: id).delete_all
      Pago.where(factura_id: id).delete_all
      self.class.where(id: id).delete_all
    end
  end

  private
    def impedir_borrado
      errors.add(:base, "Una factura no se borra; se anula")
      throw :abort
    end

    def tienda_de_la_caja
      return if sesion_caja.nil? || tienda_id.nil?

      errors.add(:tienda, "no es la tienda de la caja de la sesión") unless tienda_id == sesion_caja.caja&.tienda_id
    end

    def documento_inmutable
      cambios = changed - CAMPOS_ANULACION - %w[updated_at]
      if cambios.any?
        errors.add(:base, "Un documento fiscal emitido no se modifica (#{cambios.join(", ")}); se anula")
      end
      return unless (changed & CAMPOS_ANULACION).any?

      if estado_in_database == "anulada"
        errors.add(:base, "El documento ya está anulado")
      elsif !anulada?
        errors.add(:base, "Solo se puede anular el documento (estado, fecha y motivo de anulación)")
      end
    end
end
