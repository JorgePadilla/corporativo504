# Existencias por bodega (ver_inventario): una pestaña por bodega permitida o "Todas", búsqueda (código, nombre o
# medida) y filtros de categoría, medida, condición y "Solo bajo mínimo". Las cantidades salen de existencias, que el
# kardex mantiene igual a la suma de movimientos.
module Inventario
  class ExistenciasController < BaseController
    def index
      authorize Existencia
      @filtros = params.permit(:q, :categoria, :bodega_id, :bajo_minimo, :medida, :condicion).to_h.symbolize_keys
      @bodegas = bodegas_permitidas.to_a
      @bodega = @bodegas.find { |bodega| bodega.id.to_s == @filtros[:bodega_id].to_s }
      @columnas = @bodega ? [ @bodega ] : @bodegas.select(&:activa?)
      en_vista = Bodega.where(id: @columnas.map(&:id))

      productos = Producto.activos.con_stock.buscar(@filtros[:q]) # los servicios no llevan existencias
      productos = productos.where(categoria: @filtros[:categoria]) if @filtros[:categoria].present?
      productos = productos.con_medida(@filtros[:medida]).con_condicion(@filtros[:condicion])
      productos = productos.bajo_minimo_en(en_vista) if @filtros[:bajo_minimo] == "1"
      @productos = paginar(productos.ordenados)
      @categorias = Producto.con_stock.categorias
      @con_medidas = Producto.con_medidas?

      @cantidades = policy_scope(Existencia).where(bodega_id: en_vista.select(:id), producto_id: @productos.map(&:id))
                                            .group(:producto_id, :bodega_id).sum(:cantidad_milesimas)
      @valor_inventario = Producto.valor_en(en_vista)
    end
  end
end
