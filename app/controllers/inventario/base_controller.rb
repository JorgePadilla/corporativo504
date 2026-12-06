# Base de los controladores del frente inventario.
module Inventario
  class BaseController < ::ApplicationController
    POR_PAGINA = 50

    private
      # Bodegas que la membresía puede ver (todas o las de su tienda), activas e inactivas.
      def bodegas_permitidas = policy_scope(Bodega).includes(:tienda).ordenadas

      # Página pedida entre 1 y la última (?pagina=99999999999999999999 no llega al OFFSET de SQLite).
      # to_s: ?pagina[]=2 llega como Array.
      def paginar(relacion)
        @total = relacion.count
        @paginas = [ (@total + POR_PAGINA - 1) / POR_PAGINA, 1 ].max
        @pagina = params[:pagina].to_s.to_i.clamp(1, @paginas)
        relacion.limit(POR_PAGINA).offset((@pagina - 1) * POR_PAGINA)
      end

      # Como params.expect: si el formulario llega como texto o lista (inventario_compra=x) responde 400.
      def formulario_params(clave, *campos) = params.expect(clave => campos).to_h.symbolize_keys
  end
end
