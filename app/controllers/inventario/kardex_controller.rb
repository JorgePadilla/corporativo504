# Kardex de un producto: movimientos en orden, con entradas, salidas y saldo, por bodega o en todas las
# bodegas que la membresía puede ver. Fechas en hora de Honduras (Reportes::Periodo). Permiso: ver_kardex.
module Inventario
  class KardexController < BaseController
    DIAS_POR_OMISION = 30

    def show
      authorize MovimientoInventario, :index?
      @producto = Producto.find(params[:producto_id])
      @bodegas = bodegas_permitidas
      @bodega = @bodegas.find_by(id: params[:bodega_id]) if params[:bodega_id].present?
      @hasta = fecha(params[:hasta]) || Date.current
      @desde = fecha(params[:desde]) || (@hasta - DIAS_POR_OMISION)
      @desde, @hasta = @hasta, @desde if @desde > @hasta

      inicio = Reportes::Periodo.dia(@desde).begin
      fin = Reportes::Periodo.dia(@hasta).end
      movimientos = policy_scope(MovimientoInventario).where(producto: @producto)
      movimientos = movimientos.where(bodega: @bodega) if @bodega

      @saldo_inicial = movimientos.where(created_at: ...inicio).sum(:cantidad_milesimas)
      @movimientos = movimientos.where(created_at: inicio...fin).cronologico.includes(:bodega, :usuario, :orden_consumo).to_a
      @existencia = Existencia.where(bodega_id: (@bodega ? [ @bodega.id ] : @bodegas.map(&:id)), producto: @producto)
                              .sum(:cantidad_milesimas)
    end

    private
      def fecha(texto)
        Date.iso8601(texto.to_s) if texto.present?
      rescue Date::Error
        nil
      end
  end
end
