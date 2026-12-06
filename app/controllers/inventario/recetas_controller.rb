# Receta de insumos de un servicio (frente servicios): edit y update de /inventario/servicios/:servicio_id/receta.
# Permiso gestionar_productos y módulo inventario (RecetaItemPolicy). Solo servicios de la empresa activa: otro producto
# o el de otra empresa da 404. Se guarda reemplazando la receta completa (Inventario::Receta).
module Inventario
  class RecetasController < BaseController
    # Tope del datalist de insumos (el campo acepta cualquier código aunque no esté en la lista).
    LIMITE_INSUMOS = 500

    before_action :cargar_servicio

    def edit
      @receta = Inventario::Receta.new(servicio: @servicio)
      cargar_insumos
    end

    def update
      @receta = Inventario::Receta.new(servicio: @servicio, lineas: lineas_params)
      if @receta.guardar
        cuantos = @receta.filas.size
        detalle = cuantos.zero? ? "sin insumos" : "#{cuantos} #{cuantos == 1 ? "insumo" : "insumos"}"
        redirect_to edit_inventario_servicio_receta_path(@servicio), notice: "Receta de #{@servicio.nombre} guardada: #{detalle}."
      else
        cargar_insumos
        render :edit, status: :unprocessable_entity
      end
    end

    private
      def cargar_servicio
        authorize RecetaItem, :update?
        @servicio = Producto.servicios.find(params[:servicio_id])
      end

      def cargar_insumos
        @insumos = Producto.activos.con_stock.ordenados.limit(LIMITE_INSUMOS).to_a
        @total_insumos = @insumos.size < LIMITE_INSUMOS ? @insumos.size : Producto.activos.con_stock.count
      end

      # receta[lineas][<índice>][insumo|cantidad]. Sin filas (todas quitadas) llega solo receta[enviada]: receta vacía.
      # Una forma que no es la del formulario (receta=x, lineas como texto) responde 400.
      def lineas_params
        receta = params.require(:receta)
        raise ActionController::BadRequest, "receta mal formada" unless receta.is_a?(ActionController::Parameters)

        lineas = receta[:lineas]
        return [] if lineas.nil?
        raise ActionController::BadRequest, "lineas mal formadas" unless lineas.is_a?(ActionController::Parameters)

        lineas.values.map do |linea|
          raise ActionController::BadRequest, "línea mal formada" unless linea.is_a?(ActionController::Parameters)

          { insumo: texto(linea[:insumo]), cantidad: texto(linea[:cantidad]) }
        end
      end

      def texto(valor)
        raise ActionController::BadRequest, "campo mal formado" unless valor.nil? || valor.is_a?(String)

        valor.to_s
      end
  end
end
