# Consola plataforma: empresas (crear, editar, activar y desactivar) con sus tiendas y administradores.
class Plataforma::EmpresasController < Plataforma::BaseController
  CAMPOS = %i[razon_social nombre_comercial rtn direccion telefono email].freeze

  around_action :con_tenant_de_la_empresa, only: %i[show edit update estado]

  def index
    authorize [ :plataforma, Empresa ]
    @empresas = Empresa.order(:razon_social).to_a
    @tiendas_por_empresa = ActsAsTenant.without_tenant { Tienda.group(:empresa_id).count } # sin_tenant: conteo de tiendas de todas las empresas para la consola plataforma
    @admins_por_empresa = Membresia.activas.where(rol: "admin").group(:empresa_id).count
  end

  def show
    authorize [ :plataforma, @empresa ]
    @tiendas = Tienda.order(:establecimiento).to_a
    @admins = Membresia.de_empresa(@empresa).where(rol: "admin").includes(:usuario).order(:id).to_a
  end

  def new
    @empresa = Empresa.new
    authorize [ :plataforma, @empresa ]
  end

  def create
    @empresa = Empresa.new(params.expect(empresa: CAMPOS))
    authorize [ :plataforma, @empresa ]

    if @empresa.save
      redirect_to plataforma_empresa_path(@empresa), notice: "Empresa #{@empresa.razon_social} creada. Agregue su primera tienda y su administrador."
    else
      render :new, status: :unprocessable_content
    end
  rescue ActiveRecord::RecordNotUnique
    @empresa.errors.add(:rtn, :taken)
    render :new, status: :unprocessable_content
  end

  def edit
    authorize [ :plataforma, @empresa ]
  end

  def update
    authorize [ :plataforma, @empresa ]
    if @empresa.update(params.expect(empresa: CAMPOS))
      redirect_to plataforma_empresa_path(@empresa), notice: "Empresa actualizada."
    else
      render :edit, status: :unprocessable_content
    end
  rescue ActiveRecord::RecordNotUnique
    @empresa.errors.add(:rtn, :taken)
    render :edit, status: :unprocessable_content
  end

  # Activa o desactiva la empresa: desactivada, nadie entra a ella (EmpresaActiva la rechaza en cada request).
  def estado
    authorize [ :plataforma, @empresa ]
    @empresa.update!(activa: !@empresa.activa)
    redirect_to plataforma_empresa_path(@empresa), notice: @empresa.activa ? "Empresa activada." : "Empresa desactivada."
  end
end
