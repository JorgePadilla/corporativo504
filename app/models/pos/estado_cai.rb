# Estado del CAI de facturas (01) de una caja, para avisar en la pantalla de venta antes de que falte
# (docs/PLAN.md: "La pantalla avisa con anticipación"). Llamar con el tenant fijado.
#
#   estado = Pos::EstadoCai.new(caja)
#   estado.ultimo_numero      # último número de la serie (0 si no hay ventas)
#   estado.siguiente          # "000-001-01-00000042"
#   estado.bloqueado?         # sin rango vigente que cubra el siguiente número (vencido, agotado o sin CAI)
#   estado.por_vencer?        # < 30 días o < 500 facturas (CaiRango#por_vencer?)
#   estado.mensaje            # texto del aviso (nil si todo está bien)
class Pos::EstadoCai
  attr_reader :caja, :ultimo_numero, :numero_siguiente, :rango

  def initialize(caja, en: Date.current)
    @caja = caja
    @en = en
    rangos = CaiRango.where(caja: caja, tipo_documento: :factura).order(:rango_inicial).to_a
    @ultimo_numero = SerieDocumento.ultimo_numero(caja, :factura)
    # Con el salto de la renovación del CAI (SerieDocumento::Numeracion): lo que la emisión va a usar.
    @numero_siguiente = SerieDocumento.siguiente_numero(caja, :factura, rangos: rangos, ultimo: ultimo_numero, en: en)
    @rango = rangos.detect { |r| r.activo? && !r.vencido?(en: en) && r.cubre?(numero_siguiente) }
  end

  def siguiente = format("%s-%08d", caja.identificador(:factura), numero_siguiente)

  def bloqueado? = rango.nil?

  def por_vencer? = !bloqueado? && rango.por_vencer?(ultimo_numero, en: @en)

  def dias = rango&.dias_para_vencer(en: @en)

  def disponibles = rango&.disponibles(ultimo_numero)

  def mensaje
    if bloqueado?
      "#{caja.nombre} no puede facturar: su CAI está vencido o agotado. El administrador debe registrar el nuevo CAI que otorgue el SAR."
    elsif por_vencer?
      "CAI vence en #{dias} #{dias == 1 ? "día" : "días"} · quedan #{ActiveSupport::NumberHelper.number_to_delimited(disponibles)} facturas"
    end
  end
end
