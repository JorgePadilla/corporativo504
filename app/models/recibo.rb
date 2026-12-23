# Recibo sin CAI (docs/DECISIONES.md, 22 de diciembre de 2026): comprobante interno de una venta cobrada en caja.
# NO es documento fiscal: no lleva CAI ni consume la serie del SAR, y no entra en los reportes del SAR.
#
# - Se cobra al emitirlo (efectivo, tarjeta o transferencia; el pago va en sus columnas) y descuenta inventario
#   como una venta (kardex `venta` y el `consumo` de las recetas, con la referencia del recibo). Lo emite
#   Ventas::EmitirRecibo.
# - Correlativo propio por caja, sin huecos: `numero` y `referencia` "R-<establecimiento>-<punto>-<8 dígitos>",
#   distinta del número del SAR (000-001-01-00000001) para que nadie lo confunda con una factura.
# - Un recibo se convierte en UNA factura (01) con CAI (Ventas::FacturarRecibo) con sus líneas tal como se cobraron;
#   la conversión no mueve kardex ni vuelve a cobrar. Si esa factura se anula, el recibo vuelve a `pendiente`.
# - Un recibo pendiente se anula (admin o supervisor, con motivo: Recibo#anular!): devuelve el stock y deja de contar en
#   el cuadre de su turno, como la anulación de una factura. El número queda usado.
# - Nunca se borra. Ya guardado no cambia, salvo esos pasos de estado.
class Recibo < ApplicationRecord
  include Recibo::Anulacion

  FORMATO_REFERENCIA = "R-%s-%s-%08d".freeze
  FORMAS = %w[efectivo tarjeta transferencia].freeze
  # Campos que cambian en cada paso de estado; lo demás no cambia después de emitido.
  CAMPOS_FACTURACION = %w[estado factura_id facturado_at].freeze
  CAMPOS_ANULACION = %w[estado anulado_at anulado_por_id motivo_anulacion].freeze
  MOTIVO_MAXIMO = 250

  acts_as_tenant :empresa

  before_destroy :impedir_borrado, prepend: true

  belongs_to :tienda
  belongs_to :caja
  belongs_to :sesion_caja
  belongs_to :usuario
  belongs_to :cliente, optional: true
  belongs_to :factura, optional: true
  belongs_to :descuento_autorizado_por, class_name: "Usuario", optional: true
  belongs_to :anulado_por, class_name: "Usuario", optional: true
  has_many :items, class_name: "ReciboItem", dependent: :restrict_with_exception

  enum :estado, { pendiente: "pendiente", facturado: "facturado", anulado: "anulado" }, prefix: :estado, validate: true
  enum :forma, FORMAS.index_by(&:itself), prefix: :forma, validate: true

  scope :recientes, -> { order(created_at: :desc, id: :desc) }
  scope :buscar, lambda { |texto|
    q = "%#{sanitize_sql_like(texto.to_s.downcase)}%"
    where("LOWER(referencia) LIKE :q OR LOWER(cliente_nombre) LIKE :q OR COALESCE(cliente_rtn, '') LIKE :q " \
          "OR COALESCE(cliente_identidad, '') LIKE :q", q: q)
  }

  validates :numero, numericality: { only_integer: true, greater_than: 0 }
  validates :referencia, presence: true
  validates :cliente_nombre, presence: true
  validates :cliente_rtn, length: { is: 14 }, allow_nil: true
  validates :cliente_identidad, length: { is: 13 }, allow_nil: true
  validates :total_centavos, numericality: { only_integer: true, greater_than: 0 }
  validates :subtotal_exento_centavos, :subtotal_exonerado_centavos, :subtotal_g15_centavos, :subtotal_g18_centavos,
            :isv15_centavos, :isv18_centavos, :descuento_centavos,
            numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :factura_id, :facturado_at, presence: true, if: :estado_facturado?
  validates :anulado_at, :motivo_anulacion, presence: true, if: :estado_anulado?
  validates :motivo_anulacion, length: { maximum: MOTIVO_MAXIMO }
  validate :caja_de_la_tienda, on: :create
  validate :recibo_inmutable, on: :update

  def self.fecha_hoy = Time.current.in_time_zone(Reportes::Periodo::ZONA).to_date

  def self.referencia_para(caja, numero) = format(FORMATO_REFERENCIA, caja.tienda.establecimiento, caja.punto_emision, numero)

  def isv_centavos = isv15_centavos + isv18_centavos

  def delete = raise(ActiveRecord::ReadOnlyRecord, "Un recibo no se borra; se anula")

  # Una factura (01) de la misma empresa que sale de este recibo (Ventas::FacturarRecibo, dentro de su transacción).
  def facturar!(factura)
    unless factura.is_a?(Factura) && factura.empresa_id == empresa_id && factura.factura?
      raise ArgumentError, "factura debe ser una Factura (01) de la misma empresa"
    end

    update!(estado: :facturado, factura: factura, facturado_at: Time.current)
  end

  # La factura que salió del recibo se anuló (Facturacion::Anulacion): el recibo vuelve a quedar por facturar.
  # La mercadería y el dinero siguen siendo los del recibo (no se tocan).
  def volver_a_pendiente!
    raise ArgumentError, "solo un recibo facturado vuelve a pendiente" unless estado_facturado?

    update!(estado: :pendiente, factura: nil, facturado_at: nil)
  end

  private
    def impedir_borrado
      errors.add(:base, "Un recibo no se borra; se anula")
      throw :abort
    end

    def caja_de_la_tienda
      return if caja.nil? || tienda_id.nil?

      errors.add(:caja, "no pertenece a la tienda del recibo") unless caja.tienda_id == tienda_id
    end

    # Pasos permitidos: pendiente → facturado, facturado → pendiente (se anuló su factura), pendiente → anulado.
    def recibo_inmutable
      antes = estado_in_database
      paso = [ antes, estado ]
      permitidos = case paso
      when %w[pendiente facturado], %w[facturado pendiente] then CAMPOS_FACTURACION
      when %w[pendiente anulado] then CAMPOS_ANULACION
      when [ antes, antes ] then []
      else
        errors.add(:base, "El recibo ya está #{antes}: no puede pasar a #{estado}")
        return
      end
      cambios = changed - permitidos - %w[updated_at]
      errors.add(:base, "Un recibo emitido no se modifica (#{cambios.join(", ")})") if cambios.any?
    end
end
