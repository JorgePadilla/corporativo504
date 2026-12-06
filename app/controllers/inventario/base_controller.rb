# Base de los controladores del frente inventario.
module Inventario
  class BaseController < ::ApplicationController
    POR_PAGINA = 50

    private
      # Bodegas que la membresía puede ver (todas o las de su tienda), activas e inactivas.
      def bodegas_permitidas = policy_scope(Bodega).includes(:tienda).ordenadas

      def pagina = [ params[:pagina].to_i, 1 ].max

      def paginar(relacion)
        @pagina = pagina
        @total = relacion.count
        @paginas = [ (@total + POR_PAGINA - 1) / POR_PAGINA, 1 ].max
        relacion.limit(POR_PAGINA).offset((@pagina - 1) * POR_PAGINA)
      end

      def formulario_params(clave, *campos) = params.fetch(clave, {}).permit(*campos).to_h.symbolize_keys
  end
end
