# Catálogo de productos (inventario_root). Todos los roles lo ven (precios); costo y existencias solo con
# ver_inventario; crear y editar con gestionar_productos. No se borran: se desactivan.
module Inventario
  class ProductosController < BaseController
    ESTADOS = %w[activos inactivos todos].freeze

    ULTIMAS_COMPRAS = 10

    before_action :cargar_producto, only: %i[ edit update ]
    helper_method :ultimas_compras

    def index
      authorize Producto
      @filtros = params.permit(:q, :categoria, :isv, :estado, :medida, :condicion).to_h.symbolize_keys
      @filtros[:estado] = "activos" unless ESTADOS.include?(@filtros[:estado])

      @productos = paginar(filtrados.ordenados)
      @categorias = Producto.categorias
      @hay_productos = Producto.exists?
      @con_medidas = Producto.con_medidas?
      if policy(Producto).ver_existencias?
        @existencias = Producto.existencias_en(bodegas_permitidas, @productos.map(&:id))
        @valor_inventario = Producto.valor_en(bodegas_permitidas)
      end
    end

    def new
      # ?codigo= viene del escáner cuando el código no existe ("Crear producto con este código").
      codigo = params[:codigo].is_a?(String) ? params[:codigo].squish.presence : nil
      @producto = authorize Producto.new(unidad: "UND", tipo_isv: "g15", codigo: codigo)
    end

    # El escáner de compras, consumos, ajustes y traslados (Stimulus inventario--escaner) busca el código leído:
    #   { encontrado: true, id:, codigo:, nombre:, unidad:, opcion:, costo: "17.00" | nil } o { encontrado: false }
    # El costo promedio solo va a quien puede verlo; los servicios no se encuentran (no llevan stock).
    def por_codigo
      authorize Producto, :index?
      producto = Producto.por_codigo(params[:codigo])
      return render json: { encontrado: false } unless producto

      costo = Inventario::Montos.texto(producto.costo_centavos) if policy(Producto).ver_costos? && producto.costo_centavos.positive?
      render json: { encontrado: true, id: producto.id, codigo: producto.codigo, nombre: producto.nombre, unidad: producto.unidad,
                     opcion: producto.opcion_movimiento, costo: costo }
    end

    def create
      @producto = authorize Producto.new(producto_params)
      if @producto.save(context: :inventario)
        redirect_to inventario_productos_path(q: @producto.codigo), notice: "Producto #{@producto.nombre} creado."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      @producto.assign_attributes(producto_params)
      if @producto.save(context: :inventario)
        redirect_to inventario_productos_path(q: @producto.codigo), notice: "Producto #{@producto.nombre} actualizado."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    private
      def cargar_producto
        @producto = authorize Producto.find(params[:id])
      end

      # costo_centavos no se recibe: lo mantiene el kardex con las compras (costo promedio).
      # Los textos se limpian aquí (no con normalizes en el modelo, que cambiaría las búsquedas de otros frentes).
      def producto_params
        atributos = params.expect(producto: %i[ codigo nombre categoria unidad precio_lempiras tipo_isv stock_minimo activo servicio
                                                medida condicion ])
        # Un servicio no lleva stock mínimo (Producto::Servicio lo guarda en 0): no se lee lo que traiga el campo oculto.
        atributos.delete(:stock_minimo) if ActiveModel::Type::Boolean.new.cast(atributos[:servicio])
        %i[ codigo nombre categoria ].each { |campo| atributos[campo] = atributos[campo].to_s.squish if atributos.key?(campo) }
        atributos[:categoria] = atributos[:categoria].presence if atributos.key?(:categoria)
        # "—" (vacío) = sin condición; la medida la normaliza el modelo (mayúsculas, nil si viene vacía).
        atributos[:condicion] = atributos[:condicion].presence if atributos.key?(:condicion)
        atributos
      end

      def filtrados
        productos = Producto.buscar(@filtros[:q])
        productos = productos.where(categoria: @filtros[:categoria]) if @filtros[:categoria].present?
        productos = productos.where(tipo_isv: @filtros[:isv]) if Producto.tipo_isvs.key?(@filtros[:isv])
        productos = productos.con_medida(@filtros[:medida]).con_condicion(@filtros[:condicion])
        case @filtros[:estado]
        when "activos" then productos.activos
        when "inactivos" then productos.where(activo: false)
        else productos
        end
      end

      # "Últimas compras" del producto en la edición (garantías: a quién se le compró y a qué costo). Solo las de las
      # bodegas que la membresía ve; [] si no ve el kardex.
      def ultimas_compras
        return [] unless policy(MovimientoInventario).index?

        @ultimas_compras ||= policy_scope(MovimientoInventario).tipo_compra.where(producto_id: @producto.id)
                                                               .includes(:bodega, compra: :proveedor_registrado)
                                                               .order(created_at: :desc, id: :desc).limit(ULTIMAS_COMPRAS).to_a
      end
  end
end
