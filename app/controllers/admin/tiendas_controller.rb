# Tiendas (establecimientos del SAR) de la empresa activa. Plan y módulos solo los cambia la consola plataforma.
class Admin::TiendasController < ApplicationController
  helper Admin::AyudantesDeVista
  CAMPOS = %i[nombre establecimiento direccion telefono activa].freeze

  before_action :cargar_tienda, only: %i[edit update]

  def index
    authorize Tienda
    @tiendas = policy_scope(Tienda).order(:establecimiento).to_a
    @cajas_por_tienda = Caja.where(tienda_id: @tiendas.map(&:id)).group(:tienda_id).count
    @bodegas_por_tienda = Bodega.where(tienda_id: @tiendas.map(&:id)).group(:tienda_id).count
  end

  def new
    @tienda = authorize Tienda.new(establecimiento: siguiente_establecimiento)
  end

  def create
    @tienda = authorize Tienda.new(params.expect(tienda: CAMPOS))
    alta = Admin::AltaTienda.new(@tienda, crear_bodega: params.dig(:tienda, :crear_bodega) != "0")

    if alta.guardar
      redirect_to admin_tiendas_path, notice: "Tienda #{@tienda.nombre} creada (establecimiento #{@tienda.establecimiento})."
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit; end

  def update
    campos = policy(@tienda).cambiar_estado? ? CAMPOS : CAMPOS - %i[activa]
    @tienda.assign_attributes(params.expect(tienda: campos))
    if @tienda.save(context: :administracion)
      redirect_to admin_tiendas_path, notice: "Tienda #{@tienda.nombre} actualizada."
    else
      render :edit, status: :unprocessable_content
    end
  rescue ActiveRecord::RecordNotUnique
    @tienda.errors.add(:establecimiento, :taken)
    render :edit, status: :unprocessable_content
  end

  private
    def cargar_tienda
      authorize Tienda, :index? # sin permiso: 403 antes de buscar (no 404)
      @tienda = authorize policy_scope(Tienda).find(params[:id])
    end

    # Sugerencia: el siguiente código de establecimiento libre ("000" es la casa matriz).
    def siguiente_establecimiento
      usados = Tienda.pluck(:establecimiento).filter_map { |codigo| Integer(codigo, 10, exception: false) }
      format("%03d", (usados.max || -1) + 1).first(3)
    end
end
