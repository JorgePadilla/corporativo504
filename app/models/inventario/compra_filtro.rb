# Filtros del listado de compras: un mes (YYYY-MM) o un rango de fechas (desde/hasta, en hora de Honduras) y el
# proveedor. Lo mal escrito se ignora (no revienta ni filtra de más).
#
#   filtro = Inventario::CompraFiltro.new(params)          # mes: "2026-12" | desde: "2026-12-01", hasta: "2026-12-15"
#   filtro.aplicar(policy_scope(::Compra))                 # => relación filtrada
#   filtro.activo?                                         # => true si hay algún filtro
module Inventario
  class CompraFiltro
    ANIOS = 2000..2100

    attr_reader :mes, :desde, :hasta, :proveedor

    def initialize(params)
      @desde = fecha(params[:desde])
      @hasta = fecha(params[:hasta])
      @desde, @hasta = @hasta, @desde if @desde && @hasta && @desde > @hasta
      @mes = mes_de(params[:mes]) unless @desde || @hasta
      @proveedor = params[:proveedor].is_a?(String) ? params[:proveedor].strip.first(120) : ""
    end

    def activo? = [ mes, desde, hasta ].any? || proveedor.present?

    # "2026-12" para el campo de mes.
    def mes_texto = mes&.strftime("%Y-%m")

    def rango
      if mes
        Reportes::Periodo.mes(mes)
      elsif desde || hasta
        inicio = desde ? Reportes::Periodo.dia(desde).begin : nil
        fin = hasta ? Reportes::Periodo.dia(hasta).end : nil
        inicio...fin
      end
    end

    def aplicar(compras)
      compras = compras.where(created_at: rango) if rango
      compras.del_proveedor(proveedor)
    end

    private
      def fecha(texto)
        return unless texto.is_a?(String) && texto.match?(/\A\d{4}-\d{2}-\d{2}\z/)

        valor = Date.iso8601(texto)
        ANIOS.cover?(valor.year) ? valor : nil
      rescue Date::Error
        nil
      end

      def mes_de(texto)
        return unless texto.is_a?(String) && (partes = texto.match(/\A(\d{4})-(\d{2})\z/))

        anio = partes[1].to_i
        numero = partes[2].to_i
        ANIOS.cover?(anio) && (1..12).cover?(numero) ? Date.new(anio, numero, 1) : nil
      end
  end
end
