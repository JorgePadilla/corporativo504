# Contexto del request. Lo llena EmpresaActiva (app/controllers/concerns/empresa_activa.rb).
#
#   Current.usuario         Usuario autenticado
#   Current.sesion_usuario  SesionUsuario (login); sesion_usuario.empresa_id = empresa activa
#   Current.membresia       Membresia activa del usuario en la empresa activa (pundit_user)
#   Current.empresa         Empresa activa = tenant de acts_as_tenant
#   Current.tienda          Tienda de la membresía; nil = todas las tiendas de la empresa
#   Current.acceso_soporte  AccesoSoporte vigente si un usuario plataforma entró como soporte (membresía de admin sin guardar)
class Current < ActiveSupport::CurrentAttributes
  attribute :sesion_usuario, :usuario, :membresia, :empresa, :tienda, :acceso_soporte

  def sesion_usuario=(sesion)
    super
    self.usuario = sesion&.usuario
  end

  def rol = membresia&.rol
  def soporte? = acceso_soporte.present?

  # Tiendas que la membresía activa puede ver (todas si tienda es nil). Requiere tenant.
  def tiendas_permitidas
    return Tienda.none unless empresa

    tienda ? Tienda.where(id: tienda.id) : Tienda.all
  end
end
