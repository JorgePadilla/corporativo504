# Diferencias de caja por cajero en un periodo: turnos CERRADOS en el periodo (hora de Honduras) con lo que
# caja guardó al cerrar (diferencia_centavos = contado − esperado guardado). Negativo = faltante, positivo = sobrante.
#
#   reporte = Reportes::DiferenciasCaja.new(rango: Reportes::Periodo.mes, tiendas: Current.tiendas_permitidas)
#   reporte.por_cajero  # => [Cajero(usuario:, turnos:, faltante:, sobrante:, neto:)], los de más faltante primero
#   reporte.turnos      # => CierreSesion cerradas, cada una con su diferencia guardada
module Reportes
  class DiferenciasCaja
    Cajero = Data.define(:usuario, :turnos, :faltante, :sobrante) do
      def neto = faltante + sobrante
    end

    attr_reader :rango, :tiendas

    def initialize(rango:, tiendas:)
      @rango = rango
      @tiendas = tiendas
    end

    def turnos
      @turnos ||= CierreSesion.de_tiendas(tiendas).cerradas_en(rango).con_diferencia_guardada
                              .includes(:usuario, caja: :tienda).order(:cerrada_at).to_a
    end

    def por_cajero
      @por_cajero ||= turnos.group_by(&:usuario).map do |usuario, del_cajero|
        diferencias = del_cajero.map(&:diferencia_centavos)
        Cajero.new(usuario: usuario, turnos: del_cajero.size,
                   faltante: diferencias.select(&:negative?).sum, sobrante: diferencias.select(&:positive?).sum)
      end.sort_by { |cajero| [ cajero.faltante, cajero.usuario.nombre ] }
    end

    def faltante = por_cajero.sum(&:faltante)
    def sobrante = por_cajero.sum(&:sobrante)
    def neto = faltante + sobrante

    # El turno con el mayor faltante (para el panel), o nil.
    def mayor_faltante = turnos.select(&:faltante?).min_by(&:diferencia_centavos)
  end
end
