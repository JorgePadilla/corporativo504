# Filtros del índice de facturas: fechas (en hora de Honduras), tienda, caja, estado, tipo y búsqueda.
#
#   filtros = Fiscal::FiltroFacturas.new(params, tiendas: Current.tiendas_permitidas)
#   filtros.aplicar(policy_scope(Factura))
#
# Tienda y caja solo entre las tiendas permitidas a la membresía; estado y tipo solo con los valores de los enums.
# Sin fechas: hoy. Llamar con el tenant fijado.
class Fiscal::FiltroFacturas
  TIPOS = { "factura" => "Facturas (01)", "nota_credito" => "Notas de crédito (06)" }.freeze
  ESTADOS = { "emitida" => "Emitidas", "anulada" => "Anuladas" }.freeze

  attr_reader :desde, :hasta, :tienda_id, :caja_id, :estado, :tipo, :q, :tiendas

  def initialize(params, tiendas:)
    @tiendas = tiendas
    hoy = Date.current
    @desde = fecha(params[:desde]) || hoy
    @hasta = fecha(params[:hasta]) || [ @desde, hoy ].max
    @desde, @hasta = @hasta, @desde if @hasta < @desde
    @tienda_id = tiendas_opciones.map(&:id).find { |id| id.to_s == params[:tienda_id].to_s }
    @caja_id = cajas_opciones.map(&:id).find { |id| id.to_s == params[:caja_id].to_s }
    @estado = params[:estado].to_s.presence_in(ESTADOS.keys)
    @tipo = params[:tipo].to_s.presence_in(TIPOS.keys)
    @q = params[:q].to_s.strip.first(40).presence
  end

  def aplicar(alcance)
    alcance = alcance.where(created_at: Reportes::Periodo.dia(desde).begin...Reportes::Periodo.dia(hasta).end)
    alcance = alcance.where(tienda_id: tienda_id) if tienda_id
    alcance = alcance.where(sesion_caja_id: SesionCaja.where(caja_id: caja_id).select(:id)) if caja_id
    alcance = alcance.where(estado: estado) if estado
    alcance = alcance.where(tipo_documento: tipo) if tipo
    alcance = buscar(alcance) if q
    alcance
  end

  def tiendas_opciones = @tiendas_opciones ||= tiendas.order(:establecimiento).to_a

  def cajas_opciones
    @cajas_opciones ||= Caja.where(tienda_id: tiendas_opciones.map(&:id)).includes(:tienda).order(:tienda_id, :punto_emision).to_a
  end

  def activos? = [ tienda_id, caja_id, estado, tipo, q ].any? || desde != Date.current || hasta != Date.current

  private
    def fecha(valor)
      Date.iso8601(valor.to_s) if valor.present?
    rescue ArgumentError
      nil
    end

    # Número (completo o los últimos dígitos), nombre del cliente o RTN.
    def buscar(alcance)
      texto = "%#{ActiveRecord::Base.sanitize_sql_like(q)}%"
      digitos = q.gsub(/\D/, "")
      condicion = alcance.where("facturas.numero LIKE ?", texto).or(alcance.where("facturas.cliente_nombre LIKE ?", texto))
      condicion = condicion.or(alcance.where("facturas.cliente_rtn LIKE ?", "%#{digitos}%")) if digitos.length >= 4
      condicion
    end
end
