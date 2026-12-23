# Cuenta por cobrar a un cliente (docs/DECISIONES.md, contabilidad fase 6). Una por factura al crédito desde el inicio de la
# contabilidad (la crea el barrido: Contabilidad::CuentasPorCobrar.sincronizar!) y las que se debían al inicio (origen
# apertura: el contador las registra, contra Ajustes de apertura). El débito a Clientes de una venta lo contabiliza la
# factura (Fuentes::VentaFacturada); esta tabla es el auxiliar.
#
#   saldo = monto − abonos − notas de crédito al crédito de la factura − la factura anulada
#
# Un saldo negativo es un saldo a favor del cliente (anticipo).
class CuentaPorCobrar < ApplicationRecord
  include MontosEnTexto

  DIAS_CREDITO = 30

  acts_as_tenant :empresa

  belongs_to :factura, optional: true
  belongs_to :cliente, optional: true
  belongs_to :tienda, optional: true
  belongs_to :usuario, optional: true
  has_many :abonos, class_name: "AbonoCliente", dependent: :restrict_with_error

  enum :origen, { venta: "venta", apertura: "apertura" }, prefix: :origen, validate: true
  montos_en_texto :monto

  normalizes :cliente_nombre, :descripcion, with: ->(texto) { texto.to_s.squish.presence }

  before_validation { self.cliente_nombre ||= cliente&.nombre }

  validates :cliente_nombre, presence: true, length: { maximum: 120 }
  validates :descripcion, length: { maximum: 300 }
  validates :fecha, :vencimiento, presence: true
  validates :monto_centavos, numericality: { only_integer: true, greater_than: 0, message: "debe ser mayor que cero" }
  validate :reglas_de_apertura, on: :create, if: :origen_apertura?
  validate :vencimiento_despues_de_la_fecha

  scope :vigentes, -> { where(anulada_at: nil) }
  scope :antiguas, -> { order(:fecha, :id) }

  # Saldo que se debía al inicio de la contabilidad: Clientes contra Ajustes de apertura, en la fecha de inicio.
  def self.registrar_apertura!(usuario:, **atributos)
    cuenta = new(origen: "apertura", usuario: usuario, **atributos)
    cuenta.vencimiento ||= cuenta.fecha + DIAS_CREDITO if cuenta.fecha
    transaction do
      cuenta.save!
      Contabilidad::Asiento.contabilizar!(fecha: cuenta.empresa.contabilidad_desde, concepto: cuenta.concepto, tipo: "automatica",
                                          origen: cuenta, evento: "registro", tienda: cuenta.tienda, usuario: usuario,
                                          lineas: cuenta.lineas_de_apertura)
    end
    cuenta
  end

  def anulada? = anulada_at.present?
  def abonado_centavos = abonos.vigentes.sum(:monto_centavos)

  # Lo que las notas de crédito (vigentes) de la factura devolvieron al crédito del cliente.
  def notas_credito_centavos
    return 0 if factura_id.nil?

    ::Pago.joins(:factura).merge(::Factura.nota_credito.where(factura_referencia_id: factura_id, anulada_at: nil))
          .where(forma: "credito").sum(:monto_centavos)
  end

  def factura_anulada? = factura&.anulada_at.present?

  def saldo_centavos
    return 0 if anulada?

    monto_centavos - abonado_centavos - notas_credito_centavos - (factura_anulada? ? monto_centavos : 0)
  end

  def referencia = factura&.numero || "Saldo inicial ##{id}"
  def concepto = [ (origen_apertura? ? "Saldo inicial por cobrar" : "Cuenta por cobrar"), cliente_nombre, factura&.numero, descripcion ].compact.join(" · ").truncate(450)

  def lineas_de_apertura = [ { cuenta: :clientes, debe: monto_centavos, cliente: cliente }, { cuenta: :apertura, haber: monto_centavos } ]

  def anular!(motivo:, usuario:)
    motivo = motivo.to_s.squish
    raise Contabilidad::Error, "Escriba el motivo de la anulación." if motivo.blank?
    raise Contabilidad::Error, "Solo se anula un saldo inicial (la venta se anula con su factura)." unless origen_apertura?

    reload
    raise Contabilidad::Error, "La cuenta ya está anulada." if anulada?
    raise Contabilidad::Error, "La cuenta tiene abonos: anúlelos primero." if abonos.vigentes.exists?

    transaction do
      update!(anulada_at: Time.current, motivo_anulacion: motivo.truncate(200))
      espejo = lineas_de_apertura.map { |l| l.merge(debe: l[:haber].to_i, haber: l[:debe].to_i) }
      Contabilidad::Asiento.contabilizar!(fecha: Reportes::Periodo.hoy, concepto: "Anulación: #{concepto} (#{motivo})".truncate(500),
                                          tipo: "automatica", origen: self, evento: "anulacion", tienda: tienda, usuario: usuario, lineas: espejo)
    end
  end

  private
    def reglas_de_apertura
      desde = empresa&.contabilidad_desde
      errors.add(:fecha, "de un saldo inicial es anterior al inicio de la contabilidad") if desde && fecha && fecha >= desde
      return if factura.nil?

      errors.add(:factura, "es posterior al inicio: su cuenta por cobrar la crea el barrido") if desde && factura.created_at >= Reportes::Periodo.dia(desde).begin
      errors.add(:factura, "ya tiene su cuenta por cobrar") if CuentaPorCobrar.vigentes.where(factura_id: factura_id).exists?
    end

    def vencimiento_despues_de_la_fecha
      errors.add(:vencimiento, "es anterior a la fecha") if fecha && vencimiento && vencimiento < fecha
    end
end
