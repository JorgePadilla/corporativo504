# Salud del CAI de una caja para un tipo de documento: lo que pos muestra antes de cobrar y lo que lista la
# página CAI de fiscal (docs/PLAN.md: "La pantalla avisa con anticipación"; alertas de negocio).
#
#   salud = Facturacion::SaludCai.new(caja: caja)                  # tipo: :factura (o :nota_credito)
#   salud.estado     # => :vigente | :por_vencer | :vencido | :agotado | :fuera_de_rango | :sin_cai
#   salud.bloquea?   # vencido, agotado, fuera de rango o sin CAI: la emisión se niega (Facturacion::Emision lanza el
#                    # mismo mensaje). Fuera de rango: ningún CAI vigente cubre el siguiente número, uno empieza
#                    # después y no es la renovación de un CAI vencido (p. ej. 501..1000 porque 1..500 se usaron en
#                    # otro sistema, o 1..300 agotado y llegó 401..1400). Se resuelve con «Ajustar numeración»
#                    # (Admin::AjusteNumeracion).
#   salud.avisa?     # por vencer: < 30 días para la fecha límite o < 500 números disponibles
#   salud.mensaje    # texto para el usuario (nil si está vigente sin aviso)
#   salud.dias_restantes, salud.disponibles, salud.cai_rango, salud.siguiente_numero
#
#   Facturacion::SaludCai.de_caja(caja)   # => [salud de facturas, salud de notas de crédito]
#   Facturacion::SaludCai.de_cajas(cajas) # => las dos de cada caja, con lo de todas cargado de una vez (Precarga)
#
# La decisión de si se puede emitir es la de invoicehn (`Issuance#health` con los adaptadores de la app): el rango
# que cubre el siguiente número, vigente en la fecha de Honduras. El aviso cuenta también los rangos vigentes que
# continúan la numeración (un CAI nuevo registrado con anticipación quita el aviso). Llamar con o sin tenant: fija
# el de la caja.
#
# Renovación: si el siguiente número cae en un CAI vencido y ya hay un CAI vigente que empieza después, la emisión
# salta a ese CAI (SerieDocumento::Numeracion): la salud lo mira igual (siguiente_numero ya trae el salto).
class Facturacion::SaludCai
  ESTADOS = %i[vigente por_vencer vencido agotado fuera_de_rango sin_cai].freeze

  attr_reader :caja, :tipo, :fecha

  TIPOS = %i[factura nota_credito].freeze

  def self.de_caja(caja, en: Date.current) = de_cajas([ caja ], en: en)

  # Cajas de una misma empresa: tres consultas para todas (Facturacion::Precarga), no unas trece por caja y tipo.
  def self.de_cajas(cajas, en: Date.current)
    cajas = cajas.to_a
    return [] if cajas.empty?

    precarga = Facturacion::Precarga.new(empresa: cajas.first.empresa, cajas: cajas)
    cajas.flat_map { |caja| TIPOS.map { |tipo| new(caja: caja, tipo: tipo, en: en, precarga: precarga) } }
  end

  def initialize(caja:, tipo: :factura, en: Date.current, precarga: nil)
    @caja = caja
    @tipo = tipo.to_sym
    @fecha = en
    @precarga = precarga
    @empresa = precarga&.empresa || caja.empresa
    ActsAsTenant.with_tenant(@empresa) { calcular }
  end

  attr_reader :estado, :dias_restantes, :disponibles, :cai_rango, :siguiente_numero, :ultimo_numero

  def bloquea? = %i[vencido agotado fuera_de_rango sin_cai].include?(estado)
  def avisa? = estado == :por_vencer
  def emite? = !bloquea?

  def identificador = caja.identificador(tipo)
  def documento = tipo == :nota_credito ? "la nota de crédito" : "la factura"
  def nombre_tipo = tipo == :nota_credito ? "Notas de crédito" : "Facturas"

  def mensaje
    case estado
    when :por_vencer then mensaje_por_vencer
    when :vencido, :agotado, :fuera_de_rango, :sin_cai then mensaje_bloqueo
    end
  end

  # El mensaje de bloqueo que también usa Facturacion::Emision ("CAI vencido o agotado").
  def mensaje_bloqueo
    if estado == :fuera_de_rango
      rango = @rango_posterior
      return "No se puede emitir #{documento} en #{caja.nombre} (#{identificador}): el siguiente número " \
             "(#{siguiente_numero}) está antes del rango de su CAI vigente (#{rango.rango_inicial} a #{rango.rango_final}). " \
             "El administrador debe ajustar la numeración de la caja en Administración › Rangos CAI " \
             "(«Ajustar numeración» en el CAI que otorgó el SAR)."
    end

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
      rangos = (@precarga ? @precarga.rangos(caja, tipo) : CaiRango.where(caja: caja, tipo_documento: tipo).to_a).select(&:activo?)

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
        @rango_posterior = vigentes.select { |r| r.rango_inicial > siguiente_numero }.min_by(&:rango_inicial)
        @estado = if rangos.empty? then :sin_cai
        elsif vigentes.empty? then :vencido
        elsif @rango_posterior then :fuera_de_rango
        else :agotado
        end
      end
    end

    def por_vencer? = dias_restantes < CaiRango::DIAS_AVISO || disponibles < CaiRango::DISPONIBLES_AVISO

    def issuance
      Invoicehn::Issuance.new(store: Facturacion::InvoicehnStore.new(empresa: @empresa, precarga: @precarga),
                              sequence: Facturacion::InvoicehnSequence.new(empresa: @empresa, precarga: @precarga),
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
