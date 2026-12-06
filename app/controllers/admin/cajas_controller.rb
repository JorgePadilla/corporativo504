# Cajas (puntos de emisión del SAR) de la empresa activa: punto de emisión único por tienda y su bodega.
class Admin::CajasController < ApplicationController
  helper Admin::AyudantesDeVista
  CAMPOS = %i[tienda_id bodega_id nombre punto_emision activa].freeze

  before_action :cargar_caja, only: %i[edit update]
  before_action :cargar_opciones, only: %i[new create edit update]

  def index
    authorize Caja
    @cajas = policy_scope(Caja).includes(:tienda, :bodega).order("tiendas.establecimiento", :punto_emision)
                               .references(:tienda).to_a
  end

  def new
    tienda = @tiendas.find { |t| t.id == params[:tienda_id].to_s.to_i } || @tiendas.first
    @caja = authorize Caja.new(tienda: tienda, punto_emision: siguiente_punto(tienda),
                               bodega: @bodegas.find { |b| b.tienda_id == tienda&.id })
  end

  def create
    @caja = authorize Caja.new(atributos)

    if @caja.save(context: :administracion)
      redirect_to admin_cajas_path, notice: "Caja #{@caja.nombre} creada (#{@caja.identificador})."
    else
      render :new, status: :unprocessable_content
    end
  rescue ActiveRecord::RecordNotUnique
    @caja.errors.add(:punto_emision, :taken)
    render :new, status: :unprocessable_content
  end

  def edit; end

  def update
    @caja.assign_attributes(atributos)
    if @caja.save(context: :administracion)
      redirect_to admin_cajas_path, notice: "Caja #{@caja.nombre} actualizada."
    else
      render :edit, status: :unprocessable_content
    end
  rescue ActiveRecord::RecordNotUnique
    @caja.errors.add(:punto_emision, :taken)
    render :edit, status: :unprocessable_content
  end

  private
    def cargar_caja
      authorize Caja, :index? # sin permiso: 403 antes de buscar (no 404)
      @caja = authorize policy_scope(Caja).find(params[:id])
    end

    def cargar_opciones
      # Tiendas activas (al editar, también la actual aunque esté inactiva). Bodegas solo activas: la venta descuenta
      # de ella y el kardex no acepta una inactiva (si la actual se desactivó, hay que escoger otra).
      tiendas = policy_scope(Tienda)
      @tiendas = tiendas.activas.or(tiendas.where(id: @caja&.tienda_id)).order(:establecimiento).to_a
      @bodegas = Bodega.activas.where(tienda_id: @tiendas.map(&:id)).order(:nombre).to_a
    end

    # Tienda y bodega solo de las permitidas (de esta empresa y, si el admin está limitado, de su tienda).
    # Un id ajeno o fuera de su alcance falla con 404.
    def atributos
      datos = params.expect(caja: CAMPOS)
      datos[:tienda_id] = @tiendas.find { |t| t.id == datos[:tienda_id].to_i }&.id || raise(ActiveRecord::RecordNotFound) if datos.key?(:tienda_id)
      datos[:bodega_id] = @bodegas.find { |b| b.id == datos[:bodega_id].to_i }&.id if datos.key?(:bodega_id)
      datos
    end

    def siguiente_punto(tienda)
      return "001" if tienda.nil?

      usados = Caja.where(tienda: tienda).pluck(:punto_emision).filter_map { |punto| Integer(punto, 10, exception: false) }
      format("%03d", (usados.max || 0) + 1).first(3)
    end
end
