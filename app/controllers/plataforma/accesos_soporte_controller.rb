# "Entrar como soporte" (docs/DECISIONES.md, 12 de diciembre de 2026): el usuario plataforma entra a una empresa como
# admin de todas las tiendas durante AccesoSoporte::DURACION, con motivo. EmpresaActiva arma la membresía en cada
# request mientras el acceso esté vigente; lo que haga adentro queda a su nombre.
class Plataforma::AccesosSoporteController < Plataforma::BaseController
  before_action :cargar_empresa, only: %i[new create]
  before_action :exigir_empresa_activa, only: %i[new create]

  def new
    authorize [ :plataforma, AccesoSoporte ], :create?
    @acceso = AccesoSoporte.new(empresa: @empresa)
  end

  def create
    authorize [ :plataforma, AccesoSoporte ], :create?
    @acceso = AccesoSoporte.new(usuario: Current.usuario, empresa: @empresa, motivo: params.dig(:acceso_soporte, :motivo),
                                inicio_at: Time.current, ip_address: request.remote_ip)

    if @acceso.valid?
      cerrar_acceso_soporte # uno anterior de esta sesión, si lo había
      @acceso.save!
      session[:acceso_soporte_id] = @acceso.id
      Current.sesion_usuario.update!(empresa_id: @empresa.id)
      redirect_to root_path, notice: "Entró a #{@empresa.nombre_visible} como soporte hasta las #{hora(@acceso.expira_at)}."
    else
      render :new, status: :unprocessable_content
    end
  end

  def destroy
    authorize [ :plataforma, AccesoSoporte ], :destroy?
    acceso = AccesoSoporte.find_by(id: session[:acceso_soporte_id], usuario_id: Current.usuario.id)
    cerrar_acceso_soporte
    Current.sesion_usuario.update!(empresa_id: nil) if acceso && Current.sesion_usuario.empresa_id == acceso.empresa_id

    if acceso
      redirect_to plataforma_empresa_path(acceso.empresa_id), notice: "Salió de #{acceso.empresa.nombre_visible}.", status: :see_other
    else
      redirect_to plataforma_root_path, status: :see_other
    end
  end

  private
    def exigir_empresa_activa
      return if @empresa.activa?

      redirect_to plataforma_empresa_path(@empresa), alert: "#{@empresa.nombre_visible} está desactivada: no se puede entrar como soporte."
    end

    def hora(momento) = I18n.l(momento.in_time_zone, format: "%l:%M %P").strip
end
