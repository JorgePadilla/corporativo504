# Cuenta del banco de la empresa (docs/DECISIONES.md, contabilidad fase 4). Cada una es una subcuenta de "Bancos" (110103)
# en el catálogo: su saldo en libros es el de esa cuenta contable.
#
#   CuentaBancaria.abrir!(banco: "Banco Atlántida", numero: "1100-22", recibe_transferencias: true)
#   cuenta.saldo_libros(hasta: fecha)       # debe − haber de su cuenta contable en las partidas contabilizadas
#   cuenta.recibe_transferencias?           # el POS manda aquí los cobros por transferencia (enlace "banco")
class CuentaBancaria < ApplicationRecord
  GRUPO = "110103".freeze

  acts_as_tenant :empresa

  belongs_to :cuenta_contable
  has_many :movimientos, class_name: "MovimientoBancario", dependent: :restrict_with_error
  has_many :conciliaciones, class_name: "ConciliacionBancaria", dependent: :restrict_with_error

  normalizes :banco, :nombre, with: ->(texto) { texto.to_s.squish }
  normalizes :numero, with: ->(texto) { texto.to_s.gsub(/\s+/, "") }

  validates :banco, presence: true, length: { maximum: 80 }
  validates :numero, presence: true, length: { maximum: 40 }
  validates :nombre, presence: true, length: { maximum: 120 }
  validates_uniqueness_to_tenant :numero, scope: :banco
  valida_booleano :activa
  validate :cuenta_de_bancos

  scope :activas, -> { where(activa: true) }
  scope :en_orden, -> { order(:banco, :numero) }

  # Crea la cuenta bancaria con su subcuenta del catálogo (110103NN). La primera usa "Bancos - cuenta principal"
  # (11010301) de la plantilla, donde el POS ya dejó los cobros por transferencia. Con recibe_transferencias, el enlace
  # "banco" (cobros por transferencia del POS) pasa a esta cuenta.
  def self.abrir!(banco:, numero:, nombre: nil, recibe_transferencias: false)
    transaction do
      cuenta = new(banco: banco, numero: numero)
      cuenta.nombre = nombre.to_s.squish.presence || "#{cuenta.banco} #{cuenta.numero}"
      cuenta.validate
      raise ActiveRecord::RecordInvalid, cuenta if cuenta.errors.any? { |e| e.attribute != :cuenta_contable }

      cuenta.cuenta_contable = subcuenta_para(cuenta.nombre)
      cuenta.save!
      cuenta.recibir_transferencias! if recibe_transferencias
      cuenta
    end
  end

  def self.subcuenta_para(nombre)
    nombre_contable = "Bancos - #{nombre}".truncate(120)
    principal = CuentaContable.find_by(codigo: "#{GRUPO}01")
    if principal&.acepta_movimiento? && !exists?(cuenta_contable_id: principal.id)
      principal.update!(nombre: nombre_contable)
      return principal
    end

    CuentaContable.create!(codigo: siguiente_codigo, nombre: nombre_contable, acepta_movimiento: true)
  end

  def self.siguiente_codigo
    usados = CuentaContable.where("codigo LIKE ?", "#{GRUPO}__").pluck(:codigo).map { |c| c.last(2).to_i }
    numero = (usados.max || 0) + 1
    raise Contabilidad::Error, "El grupo Bancos ya tiene 99 cuentas." if numero > 99

    "#{GRUPO}#{format("%02d", numero)}"
  end

  def etiqueta = "#{banco} · #{numero}"

  def recibe_transferencias?
    CuentaEnlace.find_by(clave: "banco", tienda_id: nil)&.cuenta_contable_id == cuenta_contable_id
  end

  def recibir_transferencias!
    enlace = CuentaEnlace.find_or_initialize_by(clave: "banco", tienda_id: nil)
    enlace.update!(cuenta_contable: cuenta_contable)
  end

  def saldo_libros(hasta: nil)
    lineas = PartidaLinea.joins(:partida).merge(Partida.contabilizadas).where(cuenta_contable_id: cuenta_contable_id)
    lineas = lineas.where(partidas: { fecha: ..hasta }) if hasta
    debe, haber = lineas.pick(Arel.sql("COALESCE(SUM(partida_lineas.debe_centavos), 0)"), Arel.sql("COALESCE(SUM(partida_lineas.haber_centavos), 0)"))
    debe.to_i - haber.to_i
  end

  private
    def cuenta_de_bancos
      return errors.add(:cuenta_contable, "es obligatoria") if cuenta_contable.nil?
      return if cuenta_contable.codigo.start_with?(GRUPO) && cuenta_contable.acepta_movimiento?

      errors.add(:cuenta_contable, "debe ser una cuenta de movimiento del grupo Bancos (#{GRUPO})")
    end
end
