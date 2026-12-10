# Cotización / proforma previa a la venta (sin validez fiscal: no consume CAI, no registra pago ni mueve kardex).
# Una vez guardada no cambia sus líneas ni montos; solo pasa de `abierta` a `facturada` (enlazando `factura_id` al
# cobrarla en caja) o a `cancelada`. Nunca se borra para conservar el correlativo `COT-000001` por empresa.
class Cotizacion < ApplicationRecord
  include Cotizacion::Registro

  self.table_name = "cotizaciones"

  CAMPOS_FACTURACION = %w[estado factura_id facturada_at].freeze
  CAMPOS_CANCELACION = %w[estado cancelada_at].freeze

  acts_as_tenant :empresa

  before_destroy :impedir_borrado, prepend: true

  belongs_to :tienda
  belongs_to :caja, optional: true
  belongs_to :usuario
  belongs_to :cliente, optional: true
  belongs_to :factura, optional: true
  has_many :items, class_name: "CotizacionItem", dependent: :restrict_with_exception

  enum :estado, { abierta: "abierta", facturada: "facturada", cancelada: "cancelada" },
       prefix: :estado, validate: true

  validates :numero, numericality: { only_integer: true, greater_than: 0 }
  validates_uniqueness_to_tenant :numero
  validates :cliente_nombre, :vence_el, presence: true
  validates :cliente_rtn, length: { is: 14 }, allow_nil: true
  validates :cliente_identidad, length: { is: 13 }, allow_nil: true
  validates :total_centavos, numericality: { only_integer: true, greater_than: 0 }
  validates :subtotal_exento_centavos, :subtotal_exonerado_centavos, :subtotal_g15_centavos, :subtotal_g18_centavos,
            :isv15_centavos, :isv18_centavos, :descuento_centavos,
            numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :notas, length: { maximum: 1_000 }
  validates :factura_id, :facturada_at, presence: true, if: :estado_facturada?
  validates :cancelada_at, presence: true, if: :estado_cancelada?
  validate :caja_de_la_tienda, on: :create
  validate :cotizacion_inmutable, on: :update

  def isv_centavos = isv15_centavos + isv18_centavos

  def delete = raise(ActiveRecord::ReadOnlyRecord, "Una cotización no se borra; se cancela")

  private
    def impedir_borrado
      errors.add(:base, "Una cotización no se borra; se cancela")
      throw :abort
    end

    def caja_de_la_tienda
      return if caja.nil? || tienda_id.nil?

      errors.add(:caja, "no pertenece a la tienda de la cotización") unless caja.tienda_id == tienda_id
    end

    def cotizacion_inmutable
      permitidos = estado_facturada? ? CAMPOS_FACTURACION : (estado_cancelada? ? CAMPOS_CANCELACION : [])
      cambios = changed - permitidos - %w[updated_at]
      if cambios.any?
        errors.add(:base, "Una cotización emitida no se modifica (#{cambios.join(", ")})")
      end
      return unless (changed & (CAMPOS_FACTURACION | CAMPOS_CANCELACION)).any?

      if estado_in_database != "abierta"
        errors.add(:base, "La cotización ya está #{estado_in_database}")
      elsif !estado_facturada? && !estado_cancelada?
        errors.add(:base, "Solo se puede facturar o cancelar una cotización abierta")
      end
    end
end
