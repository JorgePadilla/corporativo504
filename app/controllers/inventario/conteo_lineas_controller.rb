# Lecturas de un conteo abierto (Stimulus inventario--escaner, modo "conteo"). Cada lectura se guarda en el momento.
#   POST  /inventario/conteos/:conteo_id/lineas      codigo (o producto_id) y cantidad opcional: SUMA (1 unidad si va vacía)
#   PATCH /inventario/conteos/:conteo_id/lineas/:id  cantidad: FIJA lo contado (corrección manual; 0 se permite)
# Con Accept: application/json responde { ok:, mensaje:, linea_id:, fila: (HTML de la fila), lineas: } o
# { ok: false, error: } con 422. Sin JavaScript (formulario normal) redirige al conteo con el aviso.
# Permiso: contar_inventario en la bodega del conteo (ConteoInventarioPolicy#contar?).
module Inventario
  class ConteoLineasController < BaseController
    before_action :cargar_conteo

    rescue_from Inventario::Conteo::Error do |error|
      respond_to do |format|
        format.json { render json: { ok: false, error: error.message }, status: :unprocessable_entity }
        format.any { redirect_to inventario_conteo_path(@conteo), status: :see_other, alert: error.message }
      end
    end

    def create
      authorize @conteo, :contar?
      resultado = Conteo::Lectura.new(@conteo).sumar!(codigo: params[:codigo], producto_id: params[:producto_id],
                                                      cantidad: params[:cantidad])
      linea = resultado.linea
      unidad = linea.producto.unidad
      responder(linea, "#{linea.producto.nombre}: +#{Cantidad.formatear(resultado.sumado, unidad: unidad)} " \
                       "(van #{Cantidad.formatear(linea.contado_milesimas, unidad: unidad)})")
    end

    def update
      authorize @conteo, :contar?
      linea = Conteo::Lectura.new(@conteo).fijar!(linea_id: params[:id], cantidad: params[:cantidad])
      responder(linea, "#{linea.producto.nombre}: corregido a " \
                       "#{Cantidad.formatear(linea.contado_milesimas, unidad: linea.producto.unidad)}")
    end

    private
      def cargar_conteo
        @conteo = policy_scope(ConteoInventario).find(params[:conteo_id])
      end

      def responder(linea, mensaje)
        respond_to do |format|
          format.json do
            fila = render_to_string(partial: "inventario/conteos/linea", formats: [ :html ], locals: { linea: linea, conteo: @conteo })
            render json: { ok: true, mensaje: mensaje, linea_id: linea.id, contado: linea.contado_milesimas, fila: fila,
                           lineas: @conteo.lineas.count }
          end
          format.any { redirect_to inventario_conteo_path(@conteo), status: :see_other, notice: mensaje }
        end
      end
  end
end
