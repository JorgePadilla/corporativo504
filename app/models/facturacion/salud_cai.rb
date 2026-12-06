# Salud del CAI de una caja para un tipo de documento: lo que pos muestra antes de cobrar y lo que lista la
# página CAI de fiscal (docs/PLAN.md: "La pantalla avisa con anticipación"; alertas de negocio).
#
#   salud = Facturacion::SaludCai.new(caja: caja)                  # tipo: :factura (o :nota_credito)
#   salud.estado     # => :vigente | :por_vencer | :vencido | :agotado | :sin_cai
#   salud.bloquea?   # vencido, agotado o sin CAI: la emisión se niega (Facturacion::Emision lanza el mismo mensaje)
#   salud.avisa?     # por vencer: < 30 días para la fecha límite o < 500 números disponibles
#   salud.mensaje    # texto para el usuario (nil si está vigente sin aviso)
#   salud.dias_restantes, salud.disponibles, salud.cai_rango, salud.siguiente_numero
#
#   Facturacion::SaludCai.de_caja(caja)   # => [salud de facturas, salud de notas de crédito]
#
# La decisión de si se puede emitir es la de invoicehn (`Issuance#health` con los adaptadores de la app): el rango
# que cubre el siguiente número, vigente en la fecha de Honduras. El aviso cuenta también los rangos vigentes que
# continúan la numeración (un CAI nuevo registrado con anticipación quita el aviso). Llamar con o sin tenant: fija
# el de la caja.
class Facturacion::SaludCai
  ESTADOS = %i[vigente por_vencer vencido agotado sin_cai].freeze

  attr_reader :caja, :tipo, :fecha

  def self.de_caja(caja, en: Date.current) = %i[factura nota_credito].map { |tipo| new(caja: caja, tipo: tipo, en: en) }

  def initialize(caja:, tipo: :factura, en: Date.current)
    @caja = caja
    @tipo = tipo.to_sym
    @fecha = en
    ActsAsTenant.with_tenant(caja.empresa) { calcular }
  end

  attr_reader :estado, :dias_restantes, :disponibles, :cai_rango, :siguiente_numero, :ultimo_numero

  def bloquea? = %i[vencido agotado sin_cai].include?(estado)
  def avisa? = estado == :por_vencer
  def emite? = !bloquea?

  def identificador = caja.identificador(tipo)
  def documento = tipo == :nota_credito ? "la nota de crédito" : "la factura"
  def nombre_tipo = tipo == :nota_credito ? "Notas de crédito" : "Facturas"

  def mensaje
    case estado
    when :por_vencer then mensaje_por_vencer
    when :vencido, :agotado, :sin_cai then mensaje_bloqueo
    end
  end

  # El mensaje de bloqueo que también usa Facturacion::Emision ("CAI vencido o agotado").
  def mensaje_bloqueo
    motivo =
      case estado
      when :sin_cai then "no tiene un CAI registrado"
      when :vencido then "su CAI venció el #{@vencio_el.strftime("%d/%m/%Y")}"
      else "el rango de su CAI se agotó"
      end
    "No se puede emitir #{documento} en #{caja.nombre} (#{identificador}): #{motivo}. " \
      "El administrador debe registrar el nuevo CAI que otorgue el SAR."
  end

  private
    def calcular
      salud = issuance.health(identifier: identificador, on: fecha)
      @ultimo_numero = salud[:issued]
      @siguiente_numero = salud[:next_correlative].sequence
      rangos = CaiRango.where(caja: caja, tipo_documento: tipo).activos.to_a

      if (autorizacion = salud[:active_authorization])
        @cai_rango = rangos.detect { |r| r.cai == autorizacion.cai && r.cubre?(siguiente_numero) }
        continuan = rangos.select { |r| !r.vencido?(en: fecha) && r.rango_final >= siguiente_numero }
        @disponibles = continuan.sum { |r| r.disponibles(ultimo_numero) }
        @dias_restantes = continuan.select { |r| r.disponibles(ultimo_numero).positive? }
                                   .map { |r| r.dias_para_vencer(en: fecha) }.max || autorizacion.days_remaining(fecha)
        @estado = por_vencer? ? :por_vencer : :vigente
      else
        @disponibles = 0
        vigentes = rangos.reject { |r| r.vencido?(en: fecha) }
        @cai_rango = rangos.max_by(&:fecha_limite)
        @vencio_el = @cai_rango&.fecha_limite
        @estado = if rangos.empty? then :sin_cai
        elsif vigentes.empty? then :vencido
        else :agotado
        end
      end
    end

    def por_vencer? = dias_restantes < CaiRango::DIAS_AVISO || disponibles < CaiRango::DISPONIBLES_AVISO

    def issuance
      empresa = caja.empresa
      Invoicehn::Issuance.new(store: Facturacion::InvoicehnStore.new(empresa: empresa),
                              sequence: Facturacion::InvoicehnSequence.new(empresa: empresa),
                              ledger: Facturacion::InvoicehnLedger.new)
    end

    def mensaje_por_vencer
      partes = []
      if dias_restantes < CaiRango::DIAS_AVISO
        partes << (dias_restantes.zero? ? "vence hoy" : "vence en #{dias_restantes} #{dias_restantes == 1 ? "día" : "días"}")
      end
      partes << "quedan #{disponibles} #{disponibles == 1 ? "número" : "números"}" if disponibles < CaiRango::DISPONIBLES_AVISO
      "El CAI de #{nombre_tipo.downcase} de #{caja.nombre} (#{identificador}) #{partes.to_sentence}. " \
        "Solicite el siguiente al SAR."
    end
end
