# En cada request: verifica que el usuario (activo, ver Authentication) tenga una membresía
# activa en la empresa activa de su sesión (sesiones_usuario.empresa_id), que la empresa esté
# activa y, si la membresía está limitada a una tienda, que esa tienda esté activa; si no, lo manda a escoger empresa (o a "sin acceso"). Si todo cuadra, llena Current
# y fija el tenant de acts_as_tenant.
#
#   Current.usuario / sesion_usuario / membresia / empresa / tienda (y acceso_soporte en modo soporte)
#
# Controladores que no necesitan empresa (login, escoger empresa, consola plataforma):
#
#   permitir_sin_empresa                    # todas las acciones
#   permitir_sin_empresa only: :show        # mismas opciones que skip_before_action
#
# Sin empresa no hay tenant: con require_tenant, cualquier consulta a un modelo de negocio lanza
# ActsAsTenant::Errors::NoTenantSet. La consola plataforma usa ActsAsTenant.without_tenant { }.
module EmpresaActiva
  extend ActiveSupport::Concern

  included do
    set_current_tenant_through_filter
    before_action :establecer_empresa_activa
  end

  class_methods do
    def permitir_sin_empresa(**opciones)
      skip_before_action :establecer_empresa_activa, **opciones
    end
  end

  private
    def establecer_empresa_activa
      sesion = Current.sesion_usuario
      return if sesion.nil? # acción sin login: Authentication ya decidió

      membresia = membresia_activa_para(sesion) || membresia_de_soporte_para(sesion)
      return redirigir_sin_empresa(sesion) unless membresia

      tienda = tienda_de(membresia)
      # Limitada a una tienda que ya no está (o está inactiva): se niega; nunca se abre a todas las tiendas.
      return redirigir_sin_empresa(sesion) if membresia.tienda_id && tienda.nil?

      Current.membresia = membresia
      Current.empresa = membresia.empresa
      set_current_tenant(Current.empresa)
      Current.tienda = tienda
    end

    # Tienda es tenant: se carga con la empresa de la membresía.
    def tienda_de(membresia)
      return if membresia.tienda_id.nil?

      ActsAsTenant.with_tenant(membresia.empresa) { Tienda.activas.find_by(id: membresia.tienda_id) }
    end

    def membresia_activa_para(sesion)
      return if sesion.empresa_id.nil?

      Current.usuario.membresias_vigentes.find_by(empresa_id: sesion.empresa_id)
    end

    # "Entrar como soporte" (docs/DECISIONES.md, 12 de diciembre de 2026): un usuario plataforma sin membresía en la
    # empresa entra como admin de todas las tiendas mientras su AccesoSoporte esté vigente. La membresía no se guarda:
    # vive solo en el request, y lo que haga queda a su nombre (Current.usuario).
    def membresia_de_soporte_para(sesion)
      acceso = acceso_soporte_de_la_sesion
      return if acceso.nil? || acceso.empresa_id != sesion.empresa_id

      Current.acceso_soporte = acceso
      Membresia.new(usuario: Current.usuario, empresa: acceso.empresa, rol: "admin", activa: true).tap(&:readonly!)
    end

    # El acceso de la sesión si sigue vigente. Uno vencido (o de una empresa desactivada) se cierra y se avisa.
    def acceso_soporte_de_la_sesion
      return unless (id = session[:acceso_soporte_id])

      acceso = AccesoSoporte.includes(:usuario, :empresa).find_by(id: id, usuario_id: Current.usuario.id)
      return acceso if acceso&.vigente?

      session.delete(:acceso_soporte_id)
      if acceso
        acceso.cerrar!
        @aviso_sin_empresa = "Terminó el acceso de soporte a #{acceso.empresa.nombre_visible}."
      end
      nil
    end

    def redirigir_sin_empresa(sesion)
      if sesion.empresa_id
        sesion.update!(empresa_id: nil)
        flash[:alert] = @aviso_sin_empresa || "Ya no tiene acceso a esa empresa."
      end
      redirect_to destino_sin_empresa
    end

    def destino_sin_empresa
      if Current.usuario.membresias_vigentes.exists?
        seleccion_empresa_path
      elsif Current.usuario.plataforma?
        plataforma_root_path
      else
        sin_acceso_path
      end
    end
end
