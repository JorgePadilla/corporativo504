# Usuarios de la empresa activa = sus membresías. Membresia no es tenant: todo se carga con policy_scope,
# que filtra por la empresa activa (y por tienda si el admin está limitado a una).
class Admin::MembresiasController < ApplicationController
  before_action :cargar_membresia, only: %i[edit update estado]

  def index
    authorize Membresia
    @membresias = policy_scope(Membresia).includes(:usuario).order("usuarios.nombre").references(:usuario).to_a
    @tiendas = Tienda.where(id: @membresias.filter_map(&:tienda_id)).index_by(&:id)
  end

  def new
    authorize Membresia
    @alta = Admin::AltaMembresia.new(empresa: Current.empresa, rol: "cajero", tienda_id: Current.tienda&.id)
    @tiendas = tiendas_asignables
  end

  def create
    authorize Membresia
    @alta = Admin::AltaMembresia.new(empresa: Current.empresa, **params_alta)
    @tiendas = tiendas_asignables

    unless policy(Membresia).tienda_asignable?(@alta.tienda_id)
      @alta.errors.add(:tienda_id, "no la puede asignar con su rol")
      return render :new, status: :unprocessable_content
    end

    if @alta.guardar
      aviso = @alta.usuario_nuevo? ? "Usuario #{@alta.usuario.nombre} creado." : "#{@alta.usuario.nombre} ya tenía cuenta: se agregó a la empresa."
      redirect_to admin_membresias_path, notice: aviso
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit
    @tiendas = tiendas_asignables(incluir: @membresia.tienda_id)
  end

  def update
    @tiendas = tiendas_asignables(incluir: @membresia.tienda_id)
    atributos = params.expect(membresia: %i[rol tienda_id])
    atributos[:tienda_id] = atributos[:tienda_id].presence if atributos.key?(:tienda_id)
    tienda_id = atributos.key?(:tienda_id) ? atributos[:tienda_id]&.to_i : @membresia.tienda_id

    if !policy(Membresia).tienda_asignable?(tienda_id)
      @membresia.assign_attributes(atributos)
      @membresia.errors.add(:tienda, "no la puede asignar con su rol")
      render :edit, status: :unprocessable_content
    elsif @membresia.update(atributos)
      redirect_to admin_membresias_path, notice: "Membresía de #{@membresia.usuario.nombre} actualizada."
    else
      render :edit, status: :unprocessable_content
    end
  end

  # Activa o desactiva la membresía en esta empresa (no el usuario, que es global).
  def estado
    @membresia.update!(activa: !@membresia.activa)
    accion = @membresia.activa ? "activada" : "desactivada"
    redirect_to admin_membresias_path, notice: "Membresía de #{@membresia.usuario.nombre} #{accion}."
  end

  private
    def cargar_membresia
      authorize Membresia, :index? # sin permiso: 403 antes de buscar (no 404)
      @membresia = policy_scope(Membresia).find(params[:id])
      authorize @membresia, :"#{action_name == "estado" ? "estado" : "update"}?"
    end

    def params_alta
      atributos = params.expect(membresia: %i[email nombre password rol tienda_id]).to_h.symbolize_keys
      atributos[:tienda_id] = atributos[:tienda_id].presence
      atributos
    end

    # Tiendas activas que el admin puede asignar; al editar, también la actual aunque esté inactiva
    # (si no, el selector caería en "Todas las tiendas" sin que nadie lo note).
    def tiendas_asignables(incluir: nil)
      alcance = policy_scope(Tienda)
      alcance.activas.or(alcance.where(id: incluir)).order(:establecimiento)
    end
end
