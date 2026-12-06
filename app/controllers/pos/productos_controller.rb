# Búsqueda de productos de la caja (turbo frame "pos-productos"): ?q= (nombre o código; un código exacto, como el
# del escáner, se marca para que la pantalla lo agregue solo) y ?categoria=.
class Pos::ProductosController < Pos::BaseController
  before_action :cargar_caja

  def index
    autorizar_venta
    @categoria = texto_param(:categoria).presence
    @q = texto_param(:q).to_s.strip
    @productos = buscar_productos(q: @q, categoria: @categoria)
    @existencias = existencias_de(@productos)
    @categorias = Producto.activos.where.not(categoria: [ nil, "" ]).distinct.order(:categoria).pluck(:categoria)
  end
end
