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

  def nombre_rol(rol) = t("roles.#{rol}", default: rol.to_s.capitalize)
  def nombre_plan(plan) = t("admin.planes.#{plan}", default: plan.to_s.capitalize)
  def nombre_tipo_documento(tipo) = t("admin.tipos_documento.#{tipo}", default: tipo.to_s)

  def opciones_roles = Membresia::ROLES.map { |rol| [ nombre_rol(rol), rol ] }
end
