# Cuenta del catálogo contable de la empresa (docs/DECISIONES.md, "Módulo de contabilidad"). Árbol por código: el padre
# es la cuenta cuyo código es el prefijo más largo (1 → 11 → 1101 → 110101). Solo las de movimiento llevan líneas;
# las de grupo suman a sus hijas (Contabilidad::Saldos).
#
#   tipo        activo pasivo patrimonio ingreso costo gasto
#   naturaleza  deudora (saldo = debe − haber) | acreedora (saldo = haber − debe)
#   sistema     la creó la plantilla (Contabilidad::CatalogoBase): no cambia de código ni se borra
class CuentaContable < ApplicationRecord
  TIPOS = %w[activo pasivo patrimonio ingreso costo gasto].freeze
  # Naturaleza normal por tipo (las contracuentas, como la depreciación acumulada, la cambian).
  NATURALEZA_POR_TIPO = { "activo" => "deudora", "costo" => "deudora", "gasto" => "deudora",
                          "pasivo" => "acreedora", "patrimonio" => "acreedora", "ingreso" => "acreedora" }.freeze
  # Primer dígito del código → tipo (plantilla hondureña: 1 Activo ... 6 Gastos).
  TIPO_POR_DIGITO = { "1" => "activo", "2" => "pasivo", "3" => "patrimonio", "4" => "ingreso", "5" => "costo",
                      "6" => "gasto" }.freeze

  acts_as_tenant :empresa

  belongs_to :padre, class_name: "CuentaContable", optional: true
  has_many :hijas, class_name: "CuentaContable", foreign_key: :padre_id, dependent: :restrict_with_error,
                   inverse_of: :padre
  has_many :lineas, class_name: "PartidaLinea", dependent: :restrict_with_error

  enum :tipo, TIPOS.index_by(&:itself), prefix: :tipo, validate: true
  enum :naturaleza, { deudora: "deudora", acreedora: "acreedora" }, prefix: :naturaleza, validate: true

  normalizes :codigo, with: ->(codigo) { codigo.to_s.gsub(/\D/, "") }
  normalizes :nombre, with: ->(nombre) { nombre.to_s.squish }

  validates :codigo, presence: true, format: { with: /\A\d{1,20}\z/ }
  validates_uniqueness_to_tenant :codigo
  validates :nombre, presence: true, length: { maximum: 120 }
  valida_booleano :acepta_movimiento
  valida_booleano :activa
  valida_booleano :sistema
  validate :padre_de_grupo
  validate :codigo_fijo, on: :update
  validate :grupo_sin_movimientos, on: :update

  before_validation :ubicar_en_el_arbol

  scope :activas, -> { where(activa: true) }
  scope :de_movimiento, -> { where(acepta_movimiento: true) }
  scope :en_orden, -> { order(:codigo) }

  def self.codigo!(codigo) = find_by!(codigo: codigo.to_s)

  def etiqueta = "#{codigo} #{nombre}"

  # +1 si el saldo crece por el debe (deudora), −1 si por el haber (acreedora).
  def signo = naturaleza_deudora? ? 1 : -1

  def movimientos? = lineas.exists?

  private
    # Padre = la cuenta de la empresa con el prefijo más largo del código; nivel = profundidad. El tipo sale del primer
    # dígito si no se dio (y la naturaleza, del tipo).
    def ubicar_en_el_arbol
      return if codigo.blank?

      self.tipo ||= TIPO_POR_DIGITO[codigo[0]]
      self.naturaleza ||= NATURALEZA_POR_TIPO[tipo]
      prefijos = (1...codigo.length).map { |largo| codigo[0, largo] }
      self.padre = CuentaContable.where(codigo: prefijos).where.not(id: id).max_by { |cuenta| cuenta.codigo.length }
      self.nivel = padre ? padre.nivel + 1 : 1
    end

    def padre_de_grupo
      return if padre.nil?

      errors.add(:codigo, "cuelga de #{padre.etiqueta}, que es de movimiento: hágala de grupo primero") if padre.acepta_movimiento?
      errors.add(:tipo, "debe ser el de su grupo (#{padre.tipo})") if padre.tipo != tipo
    end

    def codigo_fijo
      errors.add(:codigo, "no cambia: la cuenta ya tiene movimientos o es de la plantilla") if codigo_changed? && (sistema? || movimientos?)
    end

    def grupo_sin_movimientos
      return unless acepta_movimiento_changed?(from: true, to: false)

      errors.add(:acepta_movimiento, "no se puede quitar: la cuenta ya tiene movimientos") if movimientos?
    end
end
