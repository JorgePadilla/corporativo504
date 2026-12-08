# Frente caja-chica. Reporte de una caja chica en un periodo (Reportes::Periodo: día, semana de lunes a domingo o mes,
# en hora de Honduras): saldo inicial y final, gastos por categoría, reposiciones (cuánto salió de la caja de ventas)
# y ajustes. En pantalla (/caja_chica/:id) y en Excel.
#
#   reporte = CajaChica::Reporte.new(caja_chica:, periodo: "mes", fecha: Date.current, tipo: nil)
#   reporte.saldo_inicial            # saldo con los movimientos anteriores al periodo
#   reporte.gastos_por_categoria     # [["combustible", 45_000, 3], ...] en el orden de MovimientoCajaChica::CATEGORIAS
#   reporte.saldo_final              # saldo_inicial − gastos + reposiciones ± ajustes
#   reporte.movimientos              # del periodo (y del tipo, si se filtró), del más nuevo al más viejo
class CajaChica::Reporte
  PERIODOS = { "dia" => "Diario", "semana" => "Semanal (lunes a domingo)", "mes" => "Mensual" }.freeze
  PERIODO_POR_OMISION = "mes"

  def self.periodo_valido(periodo) = PERIODOS.key?(periodo.to_s) ? periodo.to_s : PERIODO_POR_OMISION
  def self.tipo_valido(tipo) = MovimientoCajaChica.tipos.key?(tipo.to_s) ? tipo.to_s : nil

  attr_reader :caja_chica, :periodo, :fecha, :tipo, :rango

  def initialize(caja_chica:, periodo:, fecha:, tipo: nil)
    @caja_chica = caja_chica
    @periodo = self.class.periodo_valido(periodo)
    @fecha = fecha
    @tipo = self.class.tipo_valido(tipo)
    @rango = Reportes::Periodo.public_send(@periodo, fecha)
  end

  def fechas = Reportes::Periodo.fechas(rango)

  def descripcion
    case periodo
    when "dia" then I18n.l(fechas.first, format: "%A %-d de %B de %Y").upcase_first
    when "semana" then "Semana del #{I18n.l(fechas.first, format: "%-d de %B")} al #{I18n.l(fechas.last, format: "%-d de %B de %Y")}"
    else I18n.l(fechas.first, format: "%B de %Y").upcase_first
    end
  end

  def saldo_inicial = @saldo_inicial ||= CajaChica::Saldos.saldo(caja_chica, antes_de: rango.begin)
  def saldo_final = saldo_inicial - total_gastos + total_reposiciones + total_ajustes

  def total_gastos = sumas.fetch("gasto", 0)
  def total_reposiciones = sumas.fetch("reposicion", 0)
  def total_ajustes = sumas.fetch("ajuste", 0)

  # Lo que salió de los turnos de la caja de ventas (reposiciones con movimiento_caja_id).
  def reposiciones_desde_caja
    @reposiciones_desde_caja ||= del_periodo.tipo_reposicion.where.not(movimiento_caja_id: nil).sum(:monto_centavos)
  end

  def gastos_por_categoria
    @gastos_por_categoria ||= begin
      filas = del_periodo.tipo_gasto.group(:categoria).pluck(:categoria, Arel.sql("SUM(monto_centavos)"), Arel.sql("COUNT(*)"))
      orden = MovimientoCajaChica::CATEGORIAS
      filas.sort_by { |categoria, _, _| orden.index(categoria) || orden.size }
    end
  end

  def movimientos
    relacion = del_periodo.includes(:usuario, movimiento_caja: { sesion_caja: :caja }).with_attached_comprobante
    relacion = relacion.where(tipo: tipo) if tipo
    relacion.order(created_at: :desc, id: :desc)
  end

  private
    def del_periodo = MovimientoCajaChica.where(caja_chica_id: caja_chica.id, created_at: rango)

    def sumas = @sumas ||= del_periodo.group(:tipo).sum(:monto_centavos)
end
