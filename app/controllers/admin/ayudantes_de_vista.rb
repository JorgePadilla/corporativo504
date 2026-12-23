# Ayudantes de vista del frente admin (administración de la empresa y consola plataforma). Viven aquí y no en
# app/helpers/ (que es de la fundación): cada controlador de Admin:: y Plataforma::BaseController los incluye con
# `helper Admin::AyudantesDeVista`.
module Admin::AyudantesDeVista
  TONOS_CAI = { vigente: :exito, por_vencer: :aviso, agotado: :error, vencido: :error, inactivo: :neutro }.freeze

  def badge_estado_cai(estado)
    render BadgeComponent.new(tono: TONOS_CAI.fetch(estado, :neutro), punto: true).with_content(t("admin.estados_cai.#{estado}"))
  end

  def badge_activo(activo, si: "Activa", no: "Inactiva")
    render BadgeComponent.new(tono: activo ? :exito : :neutro, punto: true).with_content(activo ? si : no)
  end

  # Invitación sin aceptar (frente correo-invitaciones): la cuenta no ha creado su contraseña. Solo para membresías
  # y usuarios activos, que son los que pueden recibir "Reenviar invitación".
  def invitacion_pendiente?(membresia) = membresia.activa && membresia.usuario.activo && membresia.usuario.pendiente_de_invitacion?

  def badge_invitacion_pendiente
    render BadgeComponent.new(tono: :aviso, punto: true).with_content("Pendiente")
  end

  def nombre_rol(rol) = t("roles.#{rol}", default: rol.to_s.capitalize)
  def nombre_plan(plan) = t("admin.planes.#{plan}", default: plan.to_s.capitalize)
  def nombre_tipo_documento(tipo) = t("admin.tipos_documento.#{tipo}", default: tipo.to_s)

  # El contador solo aparece si la empresa tiene el módulo de contabilidad (Membresia.roles_para).
  def opciones_roles(empresa = Current.empresa) = Membresia.roles_para(empresa).map { |rol| [ nombre_rol(rol), rol ] }
end
