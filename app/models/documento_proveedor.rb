# Documento de un proveedor (docs/DECISIONES.md, contabilidad fase 5): la factura de una compra de inventario o de un gasto
# operativo (agua, luz, alquiler, internet, salarios...). Se contabiliza al registrarlo (origen DocumentoProveedor, evento
# "registro"):
#
#   gasto              la cuenta de su categoría (base) + ISV crédito fiscal          contra Proveedores
#   compra_inventario  Compras recibidas por facturar (lo que el bodeguero ya metió al kardex) + ISV crédito fiscal,
#                      y la diferencia entre la base de la factura y lo recibido a Ajuste de valuación   contra Proveedores
#   de_apertura        Ajustes de apertura                                             contra Proveedores
#
# Solo la factura con CAI (comprobante factura_cai) lleva ISV y da crédito fiscal (Ley del ISV; un recibo o una planilla
# no). Al contado, el pago (PagoProveedor) se registra en el mismo paso. No se modifica ni se borra: sin pagos, se anula
# con una partida espejo (y las compras quedan libres para otra factura).
#
#   documento = DocumentoProveedor.registrar!(atributos, compras: [compra.id], pago: { medio: "banco", cuenta_bancaria: c },
#                                             usuario: Current.usuario)
#   documento.saldo_centavos   # total − pagos vigentes
class DocumentoProveedor < ApplicationRecord
  include MontosEnTexto

  TIPOS = %w[compra_inventario gasto].freeze
  COMPROBANTES = %w[factura_cai recibo planilla otro].freeze
  CONDICIONES = %w[contado credito].freeze
  FORMATO_NUMERO = /\A\d{3}-\d{3}-\d{2}-\d{8}\z/
  FORMATO_CAI = /\A[0-9A-F]{6}(-[0-9A-F]{6}){4}-[0-9A-F]{2}\z/
  TOLERANCIA_ISV = 100 # centavos: el proveedor redondea por línea

  acts_as_tenant :empresa

  belongs_to :proveedor, optional: true
  belongs_to :categoria_gasto, optional: true
  belongs_to :tienda, optional: true
  belongs_to :usuario, optional: true
  has_many :enlaces_compra, class_name: "DocumentoProveedorCompra", dependent: :restrict_with_error
  has_many :compras, through: :enlaces_compra
  has_many :pagos, class_name: "PagoProveedor", dependent: :restrict_with_error

  enum :tipo, TIPOS.index_by(&:itself), prefix: :tipo, validate: true
  enum :comprobante, COMPROBANTES.index_by(&:itself), prefix: :comprobante, validate: true
  enum :condicion, CONDICIONES.index_by(&:itself), prefix: :condicion, validate: true
  montos_en_texto :subtotal_exento, :subtotal_g15, :subtotal_g18, :isv15, :isv18

  normalizes :proveedor_nombre, :descripcion, with: ->(texto) { texto.to_s.squish.presence }
  normalizes :rtn, with: ->(rtn) { rtn.to_s.gsub(/\D/, "").presence }
  normalizes :cai, with: ->(cai) { cai.to_s.strip.upcase.presence }
  normalizes :numero, with: ->(numero) { numero.to_s.strip.presence }

  before_validation :completar

  validates :proveedor_nombre, presence: true, length: { maximum: 120 }
  validates :descripcion, length: { maximum: 300 }
  validates :fecha_documento, presence: true
  validates :rtn, length: { is: 14, message: "debe tener 14 dígitos" }, allow_nil: true
  validates :total_centavos, numericality: { greater_than: 0, message: "debe ser mayor que cero" }
  validate :factura_con_cai, :isv_de_la_tasa, :fechas, :reglas_del_tipo, on: :create

  scope :vigentes, -> { where(anulado_at: nil) }
  scope :recientes, -> { order(fecha_documento: :desc, id: :desc) }
  scope :del_mes, ->(fecha) { where(fecha_documento: fecha.beginning_of_month..fecha.end_of_month) }

  def self.registrar!(atributos, usuario:, compras: [], pago: nil)
    documento = new(atributos.merge(usuario: usuario))
    transaction do
      documento.vincular_compras!(Array(compras).compact_blank)
      documento.validate!
      documento.save!
      documento.contabilizar!
      PagoProveedor.registrar!(documento: documento, monto_centavos: documento.total_centavos, fecha: documento.fecha_documento,
                               usuario: usuario, **pago.to_h.symbolize_keys) if documento.condicion_contado?
    end
    documento
  end

  def base_centavos = subtotal_exento_centavos + subtotal_g15_centavos + subtotal_g18_centavos
  def isv_centavos = isv15_centavos + isv18_centavos
  def credito_fiscal_centavos = comprobante_factura_cai? && !de_apertura? ? isv_centavos : 0
  def anulado? = anulado_at.present?
  def pagado_centavos = pagos.vigentes.sum(:monto_centavos)
  def saldo_centavos = anulado? ? 0 : total_centavos - pagado_centavos
  def vencimiento = fecha_vencimiento || fecha_documento
  def etiqueta = [ proveedor_nombre, numero ].compact.join(" · ")
  def valor_compras_centavos = enlaces_compra.sum { |e| e.valor_centavos }

  def partida = Partida.find_by(origen: self, evento: "registro")

  # Liga las compras (del kardex, ya contabilizadas contra "compras por facturar") que cubre esta factura.
  def vincular_compras!(ids)
    return if ids.empty?
    raise Contabilidad::Error, "Solo una factura de compra de inventario cubre compras." unless tipo_compra_inventario? && !de_apertura?

    ::Compra.where(id: ids).find_each do |compra|
      valor = DocumentoProveedorCompra.valor_por_facturar(compra)
      raise Contabilidad::Error, "La compra ##{compra.id} (#{compra.proveedor}) ya tiene factura." if DocumentoProveedorCompra.vigentes.exists?(compra_id: compra.id)

      enlaces_compra.build(compra: compra, valor_centavos: valor)
    end
  end

  def contabilizar!
    Contabilidad::Asiento.contabilizar!(fecha: fecha_contable, concepto: concepto, tipo: "automatica", origen: self, evento: "registro",
                                        tienda: tienda_contable, usuario: usuario, lineas: lineas)
  end

  def anular!(motivo:, usuario:)
    motivo = motivo.to_s.squish
    raise Contabilidad::Error, "Escriba el motivo de la anulación." if motivo.blank?

    reload
    raise Contabilidad::Error, "El documento ya está anulado." if anulado?
    raise Contabilidad::Error, "El documento tiene pagos: anúlelos primero." if pagos.vigentes.exists?

    transaction do
      update!(anulado_at: Time.current, motivo_anulacion: motivo.truncate(200))
      enlaces_compra.where(liberado_at: nil).update_all(liberado_at: Time.current, updated_at: Time.current)
      espejo = partida.lineas.map do |l|
        { cuenta: l.cuenta_contable, debe: l.haber_centavos, haber: l.debe_centavos, tienda: l.tienda, proveedor: l.proveedor, descripcion: l.descripcion }
      end
      Contabilidad::Asiento.contabilizar!(fecha: Reportes::Periodo.hoy, concepto: "Anulación: #{concepto} (#{motivo})".truncate(500),
                                          tipo: "automatica", origen: self, evento: "anulacion", tienda: tienda_contable,
                                          usuario: usuario, lineas: espejo)
    end
  end

  def concepto
    clase = { "factura_cai" => "Factura", "recibo" => "Recibo", "planilla" => "Planilla", "otro" => "Documento" }.fetch(comprobante)
    que = de_apertura? ? "saldo inicial" : (tipo_gasto? ? categoria_gasto&.nombre.to_s.downcase : "compra de inventario")
    [ "#{clase} de #{proveedor_nombre}", numero, que, descripcion ].compact_blank.join(" · ").truncate(450)
  end

  private
    def fecha_contable = de_apertura? ? empresa.contabilidad_desde : fecha_documento
    def tienda_contable = tienda || compras.first&.bodega&.tienda

    def lineas
      cxp = { cuenta: :proveedores, haber: total_centavos, proveedor: proveedor }
      return [ { cuenta: :apertura, debe: total_centavos }, cxp ] if de_apertura?

      isv = { cuenta: :isv_credito, debe: credito_fiscal_centavos }
      if tipo_gasto?
        [ { cuenta: categoria_gasto.cuenta_contable, debe: total_centavos - credito_fiscal_centavos }, isv, cxp ]
      else
        valor = valor_compras_centavos
        [ { cuenta: :compras_por_facturar, debe: valor }, { cuenta: :ajuste_valuacion, debe: base_centavos - valor }, isv, cxp ]
      end
    end

    def completar
      self.total_centavos = base_centavos + isv_centavos
      self.proveedor_nombre ||= proveedor&.nombre
      self.rtn ||= proveedor&.rtn
      self.categoria_gasto = nil if tipo_compra_inventario?
    end

    def factura_con_cai
      return unless comprobante_factura_cai?

      errors.add(:rtn, "es obligatorio en una factura con CAI") if rtn.blank?
      errors.add(:cai, "no es válido (formato XXXXXX-XXXXXX-XXXXXX-XXXXXX-XXXXXX-XX)") unless cai.to_s.match?(FORMATO_CAI)
      errors.add(:numero, "no es válido (formato 000-001-01-00000001)") unless numero.to_s.match?(FORMATO_NUMERO)
      if rtn && numero && DocumentoProveedor.vigentes.comprobante_factura_cai.where(rtn: rtn, numero: numero).where.not(id: id).exists?
        errors.add(:numero, "ya está registrado para este RTN")
      end
    end

    # ISV = tasa × base (con tolerancia por el redondeo del proveedor); sin CAI no lleva ISV (va todo como base).
    def isv_de_la_tasa
      unless comprobante_factura_cai?
        errors.add(:isv15, "solo va en una factura con CAI") if isv_centavos.positive?
        return
      end
      { isv15: [ subtotal_g15_centavos, 15 ], isv18: [ subtotal_g18_centavos, 18 ] }.each do |campo, (base, tasa)|
        esperado = ((base * tasa) + 50) / 100 # medio hacia arriba, en enteros
        errors.add(campo, "no corresponde al #{tasa} % de la base (#{Dinero.lempiras(esperado)})") if (public_send(:"#{campo}_centavos") - esperado).abs > TOLERANCIA_ISV
      end
    end

    def fechas
      return if fecha_documento.nil?

      desde = empresa&.contabilidad_desde
      errors.add(:fecha_documento, "no puede ser futura") if fecha_documento > Reportes::Periodo.hoy
      if de_apertura?
        errors.add(:fecha_documento, "de un saldo inicial es anterior al inicio de la contabilidad") if desde && fecha_documento >= desde
      elsif desde && fecha_documento < desde
        errors.add(:fecha_documento, "es anterior al inicio de la contabilidad (#{I18n.l(desde)}): regístrelo como saldo inicial")
      end
      errors.add(:fecha_vencimiento, "es anterior a la fecha del documento") if fecha_vencimiento && fecha_vencimiento < fecha_documento
    end

    def reglas_del_tipo
      errors.add(:categoria_gasto, "es obligatoria en un gasto") if tipo_gasto? && categoria_gasto.nil?
      errors.add(:condicion, "de un saldo inicial es al crédito (se pagó después del inicio)") if de_apertura? && condicion_contado?
      if tipo_compra_inventario? && !de_apertura? && enlaces_compra.empty?
        errors.add(:base, "Escoja las compras que cubre la factura (las que registró el bodeguero)")
      end
    end
end
