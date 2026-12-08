# Proveedores de la empresa, con un código (A–Z y 0–9) que va en la etiqueta para saber a quién se le compró (garantías).
# Ver el listado: gestionar_proveedores o registrar_compras; crear y editar: gestionar_proveedores (ProveedorPolicy).
# No se borran (tienen compras): se desactivan, y un proveedor inactivo ya no se ofrece al registrar una compra.
# Con ?volver=compra, al crear vuelve al formulario de compra con el proveedor escogido.
module Inventario
  class ProveedoresController < BaseController
    ESTADOS = %w[activos inactivos todos].freeze

    before_action :cargar_proveedor, only: %i[ edit update ]

    def index
      authorize Proveedor
      @filtros = params.permit(:q, :estado).to_h.symbolize_keys.transform_values { |valor| valor.to_s.strip.first(120) }
      @filtros[:estado] = "activos" unless ESTADOS.include?(@filtros[:estado])
      @proveedores = paginar(filtrados.por_nombre).to_a
      @hay_proveedores = policy_scope(Proveedor).exists?
      @ver_compras = policy(::Compra).index?
      if @ver_compras
        @compras_por_proveedor = policy_scope(::Compra).where(proveedor_id: @proveedores.map(&:id)).group(:proveedor_id).count
      end
    end

    def new
      @proveedor = authorize Proveedor.new
    end

    def create
      @proveedor = authorize Proveedor.new(proveedor_params)
      guardar(:new)
    end

    def edit
    end

    def update
      @proveedor.assign_attributes(proveedor_params)
      guardar(:edit)
    end

    private
      def cargar_proveedor
        @proveedor = authorize policy_scope(Proveedor).find(params[:id])
      end

      def proveedor_params
        atributos = params.expect(proveedor: %i[ codigo nombre rtn telefono contacto notas activo ])
        %i[ telefono contacto ].each { |campo| atributos[campo] = atributos[campo].to_s.squish.presence if atributos.key?(campo) }
        atributos[:notas] = atributos[:notas].to_s.strip.presence if atributos.key?(:notas)
        atributos
      end

      # Busca el texto en el código o en el nombre (LIKE de SQLite; % y _ se buscan como letras).
      def filtrados
        proveedores = policy_scope(Proveedor)
        proveedores = case @filtros[:estado]
        when "activos" then proveedores.activos
        when "inactivos" then proveedores.where(activo: false)
        else proveedores
        end
        texto = @filtros[:q].to_s
        return proveedores if texto.empty?

        patron = "%#{Proveedor.sanitize_sql_like(texto)}%"
        proveedores.where("proveedores.codigo LIKE :patron ESCAPE '\\' OR proveedores.nombre LIKE :patron ESCAPE '\\'", patron: patron)
      end

      def volver_a_compra? = params[:volver] == "compra" && @proveedor.activo? && policy(::Compra).create?

      def guardar(vista)
        if @proveedor.save
          if vista == :new && volver_a_compra?
            redirect_to new_inventario_compra_path(proveedor_id: @proveedor.id), notice: "Proveedor #{@proveedor.opcion} creado."
          else
            redirect_to inventario_proveedores_path(q: @proveedor.codigo, estado: "todos"), notice: "Proveedor #{@proveedor.opcion} guardado."
          end
        else
          render vista, status: :unprocessable_entity
        end
      rescue ActiveRecord::RecordNotUnique
        @proveedor.errors.add(:codigo, :taken)
        render vista, status: :unprocessable_entity
      end
  end
end
