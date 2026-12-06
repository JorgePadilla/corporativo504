# Bodegas: verlas con ver_inventario; crearlas y editarlas con gestionar_bodegas (admin).
# No se borran (tienen kardex): se desactivan. La tienda se escoge entre las tiendas permitidas.
module Inventario
  class BodegasController < BaseController
    before_action :cargar_bodega, only: %i[ edit update ]

    def index
      authorize Bodega
      @bodegas = bodegas_permitidas.to_a
      ids = @bodegas.map(&:id)
      @productos_con_stock = Existencia.where(bodega_id: ids).where.not(cantidad_milesimas: 0).group(:bodega_id).count
      @valores = valores_por_bodega(ids) if policy(Producto).ver_costos?
    end

    def new
      @bodega = authorize Bodega.new(tienda: Current.tienda)
      @tiendas = tiendas
    end

    def create
      @bodega = authorize Bodega.new(bodega_params)
      guardar(:new)
    end

    def edit
      @tiendas = tiendas
    end

    def update
      @bodega.assign_attributes(bodega_params)
      guardar(:edit)
    end

    private
      def cargar_bodega
        @bodega = authorize policy_scope(Bodega).find(params[:id])
      end

      def tiendas = Current.tiendas_permitidas.order(:establecimiento)

      def bodega_params
        atributos = params.expect(bodega: %i[ nombre tienda_id activa ])
        atributos[:nombre] = atributos[:nombre].to_s.squish if atributos.key?(:nombre)
        # Solo una tienda permitida de la empresa activa (otra empresa o tienda queda en blanco y no valida).
        atributos[:tienda_id] = tiendas.find_by(id: atributos[:tienda_id])&.id if atributos.key?(:tienda_id)
        atributos
      end

      # { bodega_id => centavos } a costo promedio, en una sola consulta (una bodega sin existencias no sale: 0).
      # Igual que Producto.valor_en: redondeo medio hacia arriba por bodega.
      def valores_por_bodega(ids)
        Existencia.where(bodega_id: ids).joins(:producto).group(:bodega_id)
                  .sum("existencias.cantidad_milesimas * productos.costo_centavos")
                  .transform_values { |milesimas_por_centavo| Rational(milesimas_por_centavo, Cantidad::ESCALA).round(half: :up) }
      end

      def guardar(vista)
        if @bodega.save(context: :inventario)
          redirect_to inventario_bodegas_path, notice: "Bodega #{@bodega.nombre} guardada."
        else
          @tiendas = tiendas
          render vista, status: :unprocessable_entity
        end
      end
  end
end
