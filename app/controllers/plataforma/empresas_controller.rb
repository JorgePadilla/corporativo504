# Consola plataforma: empresas (crear, editar, activar y desactivar) con sus tiendas y administradores. La lista (index),
# el Resumen (show) y aplicar el plan a todas las tiendas son del frente plataforma-panel.
class Plataforma::EmpresasController < Plataforma::BaseController
  CAMPOS = %i[razon_social nombre_comercial rtn direccion telefono email].freeze

  around_action :con_tenant_de_la_empresa, only: %i[show edit update estado aplicar_plan]

  # Lista de clientes: una fila por empresa con tiendas, usuarios, planes, suscripción e implementación
  # (Plataforma::Panel, consultas agrupadas). ?estado= filtra por el estado de la suscripción.
  def index
    authorize [ :plataforma, Empresa ]
    @panel = Plataforma::Panel.new
    @estado = params[:estado].to_s.presence_in(Suscripcion::ESTADOS.map(&:to_s))
    @filas = @panel.filas(estado: @estado)
  end

  # Pestaña "Resumen": tiendas con su plan y módulos, administradores y conteos.
  def show
    authorize [ :plataforma, @empresa ]
    @tiendas = Tienda.order(:establecimiento).to_a
    @admins = Membresia.de_empresa(@empresa).where(rol: "admin").includes(:usuario).order(:id).to_a
    @usuarios_activos = Membresia.de_empresa(@empresa).activas.joins(:usuario).merge(Usuario.activos).count
    @suscripcion = Suscripcion.find_by(empresa_id: @empresa.id)
    @accesos_soporte = @empresa.accesos_soporte.recientes.includes(:usuario, :empresa).limit(10).to_a
  end

  # Pone el plan escogido a todas las tiendas de la empresa, con sus módulos sugeridos (MODULOS_POR_PLAN), todo o nada.
  # Después se pueden ajustar los módulos de cada tienda a mano.
  def aplicar_plan
    authorize [ :plataforma, @empresa ]
    plan = params[:plan].to_s
    unless Tienda.plans.key?(plan)
      return redirect_to plataforma_empresa_path(@empresa), alert: "Escoja un plan válido."
    end

    tiendas = Tienda.order(:id).to_a
    Tienda.transaction do
      tiendas.each do |tienda|
        tienda.plan = plan
        tienda.modulos_activos = Tienda::Administracion::MODULOS_POR_PLAN.fetch(plan)
        tienda.save!(context: :administracion)
      end
    end
    redirect_to plataforma_empresa_path(@empresa),
                notice: "Plan #{helpers.nombre_plan(plan)} aplicado a #{tiendas.size} #{tiendas.one? ? "tienda" : "tiendas"}, con sus módulos."
  rescue ActiveRecord::RecordInvalid => e
    redirect_to plataforma_empresa_path(@empresa),
                alert: "No se aplicó el plan: #{e.record.nombre} — #{e.record.errors.full_messages.to_sentence}."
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
  # El formulario manda el estado deseado (activa=1 activa; sin él o con 0, desactiva): repetir la petición no
  # deshace la anterior.
  def estado
    authorize [ :plataforma, @empresa ]
    activa = params[:activa] == "1"
    if @empresa.activa == activa
      aviso = activa ? "La empresa ya estaba activa." : "La empresa ya estaba desactivada."
    else
      @empresa.update!(activa: activa)
      aviso = activa ? "Empresa activada." : "Empresa desactivada."
    end
    redirect_to plataforma_empresa_path(@empresa), notice: aviso
  end
end
