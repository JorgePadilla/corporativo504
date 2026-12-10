# Filtros del índice de cotizaciones: estado (incluye vigentes/vencidas), tienda y búsqueda por número, nombre o RTN.
# Por defecto muestra los últimos 30 días (vigencia habitual de 15 días), en hora de Honduras.
class Pos::FiltroCotizaciones
  ESTADOS = {
    "vigente" => "Vigentes",
    "vencida" => "Vencidas",
    "facturada" => "Facturadas",
    "cancelada" => "Canceladas"
  }.freeze

  DIAS_POR_DEFECTO = 30

  attr_reader :desde, :hasta, :tienda_id, :estado, :q, :tiendas

  def initialize(params, tiendas:)
    @tiendas = tiendas
    hoy = Cotizacion.fecha_hoy
    @desde = fecha(params[:desde]) || (hoy - DIAS_POR_DEFECTO)
    @hasta = fecha(params[:hasta]) || [ @desde, hoy ].max
    @desde, @hasta = @hasta, @desde if @hasta < @desde
    @tienda_id = tiendas_opciones.map(&:id).find { |id| id.to_s == params[:tienda_id].to_s }
    @estado = params[:estado].to_s.presence_in(ESTADOS.keys)
    @q = params[:q].to_s.strip.first(50).presence
  end

  def aplicar(alcance)
    alcance = alcance.where(created_at: Reportes::Periodo.dia(desde).begin...Reportes::Periodo.dia(hasta).end)
    alcance = alcance.where(tienda_id: tienda_id) if tienda_id
    alcance = filtrar_estado(alcance) if estado
    alcance = alcance.buscar(q) if q
    alcance
  end

  def tiendas_opciones = @tiendas_opciones ||= tiendas.order(:establecimiento).to_a

  def activos?
    hoy = Cotizacion.fecha_hoy
    [ tienda_id, estado, q ].any? || desde != (hoy - DIAS_POR_DEFECTO) || hasta != hoy
  end

  private
    def fecha(valor)
      Date.iso8601(valor.to_s) if valor.present?
    rescue ArgumentError
      nil
    end

    def filtrar_estado(alcance)
      case estado
      when "vigente" then alcance.vigentes
      when "vencida" then alcance.vencidas
      when "facturada" then alcance.estado_facturada
      when "cancelada" then alcance.estado_cancelada
      else alcance
      end
    end
end
