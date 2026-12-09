# Avisos de vencimiento a los admins de cada empresa (docs/CONTRATOS.md, "Correo", frente correo-avisos). Lo corre
# AvisosSuscripcionJob todos los días a las 7 a. m. (config/recurring.yml).
#
#   avisos = Plataforma::AvisosSuscripcion.new          # hoy: Date.current (fecha de Honduras)
#   avisos.pendientes                                   # => [Aviso], las suscripciones a las que les toca aviso hoy
#   avisos.enviar!                                      # encola los correos y guarda la clave; => correos encolados
#
# Le toca aviso a una suscripción no suspendida, de una empresa activa, cuando faltan 7, 3, 1 o 0 días para su
# vencimiento (vence_el: lo pagado o el fin de la prueba) o el primer día vencida (-1). La clave del aviso es
# "<vence_el>:<días>" (p. ej. "2026-12-31:7") y se guarda en suscripciones.ultimo_aviso: correr dos veces el mismo día
# no repite el correo, y una renovación (otro vence_el) vuelve a avisar en sus días. Si la empresa no tiene a quién
# avisar (ningún admin activo con contraseña creada; p. ej. el único admin tiene la invitación pendiente), no se guarda la
# clave: el resumen diario de la plataforma la muestra en "Avisos que no salieron" y, si aparece un admin ese mismo día,
# la siguiente corrida le avisa.
#
# Suscripcion, Membresia, Usuario y Empresa no son tenant: estas consultas cruzan empresas sin salir de ninguno.
class Plataforma::AvisosSuscripcion
  DIAS = [ 7, 3, 1, 0, -1 ].freeze

  # destinatarios: los Usuario a quienes se les manda (admins activos de la empresa, sin invitación pendiente).
  Aviso = Data.define(:suscripcion, :dias, :clave, :destinatarios) do
    def vencida? = dias.negative?
  end

  attr_reader :hoy

  def initialize(hoy: Date.current)
    @hoy = hoy
  end

  def self.clave(vence_el, dias) = "#{vence_el.iso8601}:#{dias}"

  def pendientes
    @pendientes ||= begin
      candidatas = Suscripcion.where(suspendida_manual: false).joins(:empresa).merge(Empresa.activas)
                              .where("COALESCE(suscripciones.pagado_hasta, suscripciones.prueba_hasta) IN (?)", DIAS.map { |d| hoy + d })
                              .includes(:empresa).order(:id).to_a
      admins = admins_por_empresa(candidatas.map(&:empresa_id))
      candidatas.filter_map do |suscripcion|
        dias = suscripcion.dias_para_vencer(hoy: hoy)
        clave = self.class.clave(suscripcion.vence_el, dias)
        next if suscripcion.ultimo_aviso == clave

        Aviso.new(suscripcion: suscripcion, dias: dias, clave: clave, destinatarios: admins.fetch(suscripcion.empresa_id, []))
      end
    end
  end

  # Encola un correo por admin y guarda la clave. Dentro de with_lock (BEGIN IMMEDIATE en SQLite) y con la clave leída
  # otra vez: si otra corrida ya avisó, esta no repite. Devuelve cuántos correos encoló.
  def enviar!
    pendientes.sum do |aviso|
      next 0 if aviso.destinatarios.empty?

      aviso.suscripcion.with_lock do
        next 0 if aviso.suscripcion.ultimo_aviso == aviso.clave

        aviso.destinatarios.each { |usuario| correo(aviso, usuario).deliver_later }
        aviso.suscripcion.update_column(:ultimo_aviso, aviso.clave)
        aviso.destinatarios.size
      end
    end
  end

  private
    def correo(aviso, usuario)
      if aviso.vencida?
        SuscripcionesMailer.vencida(aviso.suscripcion, usuario)
      else
        SuscripcionesMailer.por_vencer(aviso.suscripcion, usuario, aviso.dias)
      end
    end

    # { empresa_id => [Usuario] }: membresía activa con rol admin, usuario activo y con contraseña creada.
    def admins_por_empresa(empresa_ids)
      return {} if empresa_ids.empty?

      Membresia.activas.where(empresa_id: empresa_ids, rol: "admin").joins(:usuario).merge(Usuario.activos)
               .where.not(usuarios: { clave_creada_at: nil }).includes(:usuario).order(:id)
               .group_by(&:empresa_id).transform_values { |membresias| membresias.map(&:usuario) }
    end
end
