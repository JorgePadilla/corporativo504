# Consola plataforma: tiendas de una empresa, con su plan y sus módulos (tiendas.modulos).
class Plataforma::TiendasController < Plataforma::BaseController
  CAMPOS = [ :nombre, :establecimiento, :direccion, :telefono, :plan, :activa, { modulos_activos: [] } ].freeze

  around_action :con_tenant_de_la_empresa

  def new
    @tienda = Tienda.new(plan: "basico", establecimiento: Tienda.none? ? "000" : nil)
    authorize [ :plataforma, @tienda ]
  end

  def create
    @tienda = Tienda.new(atributos)
    authorize [ :plataforma, @tienda ]

    if Admin::AltaTienda.new(@tienda, crear_bodega: params.dig(:tienda, :crear_bodega) != "0").guardar
      redirect_to plataforma_empresa_path(@empresa), notice: "Tienda #{@tienda.nombre} creada."
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit
    @tienda = Tienda.find(params[:id])
    authorize [ :plataforma, @tienda ]
  end

  def update
    @tienda = Tienda.find(params[:id])
    authorize [ :plataforma, @tienda ]
    @tienda.assign_attributes(atributos)

    if @tienda.save(context: :administracion)
      redirect_to plataforma_empresa_path(@empresa), notice: "Tienda #{@tienda.nombre} actualizada."
    else
      render :edit, status: :unprocessable_content
    end
  rescue ActiveRecord::RecordNotUnique
    @tienda.errors.add(:establecimiento, :taken)
    render :edit, status: :unprocessable_content
  end

  private
    # Sin ningún módulo marcado el formulario no manda la lista: se guardan todos apagados.
    def atributos
      datos = params.expect(tienda: CAMPOS)
      datos[:modulos_activos] = Array(datos[:modulos_activos]).compact_blank
      datos
    end
end
