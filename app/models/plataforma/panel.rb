# Consola de super admin (docs/DECISIONES.md, 9 de diciembre de 2026): los ingresos de la plataforma (lo que pagan las
# empresas clientes, no sus ventas) y una fila por empresa para la lista de clientes.
#
#   panel = Plataforma::Panel.new                       # hoy: Date.current (fecha de Honduras)
#   panel.mrr_centavos                                  # USD
#   panel.cobrado_mes / panel.cobrado_anio              # Cobro (suscripciones USD, implementaciones L)
#   panel.ingresos_por_mes                              # últimos 12 meses, el más reciente primero
#   panel.filas(estado: :vencida)                       # lista de empresas
#
# Las monedas no se mezclan: suscripciones en centavos de USD, implementaciones en centavos de lempiras; nunca se
# convierten ni se suman entre sí. Todo sale de consultas agrupadas (una por tabla, memoizadas), sin N+1: el estado de
# cada suscripción se calcula en Ruby con un solo `hoy`.
class Plataforma::Panel
  MESES = 12
  ESTADOS_MRR = %i[activa por_vencer].freeze
  # Etiqueta y tono (BadgeComponent) de cada estado de Suscripcion::ESTADOS.
  ESTADOS = {
    prueba: [ "Prueba", :acento ], activa: [ "Activa", :exito ], por_vencer: [ "Por vencer", :aviso ],
    vencida: [ "Vencida", :error ], suspendida: [ "Suspendida", :neutro ], sin_control: [ "Sin control", :neutro ]
  }.freeze

  Cobro = Data.define(:suscripciones_centavos, :implementaciones_centavos)
  IngresoMes = Data.define(:mes, :suscripciones_centavos, :implementaciones_centavos)
  # tipo: :vence (vence en 7 días o ya venció), :sin_suscripcion, :saldo_implementacion o :sin_admin.
  Aviso = Data.define(:fila, :tipo)

  # Una empresa en la lista de clientes. planes: { "pro" => 2, "basico" => 1 } (tiendas por plan).
  Fila = Data.define(:empresa, :suscripcion, :estado, :tiendas, :planes, :usuarios_activos, :admins_activos,
                     :implementacion_pagada_centavos, :ultimo_pago_el) do
    def monto_mensual_centavos = suscripcion&.monto_mensual_centavos
    def vence_el = suscripcion&.vence_el
    def implementacion_centavos = suscripcion&.implementacion_centavos.to_i
    def saldo_implementacion_centavos = [ implementacion_centavos - implementacion_pagada_centavos, 0 ].max
  end

  attr_reader :hoy

  def initialize(hoy: Date.current)
    @hoy = hoy
  end

  # Suma de la mensualidad (USD) de las suscripciones activas o por vencer.
  def mrr_centavos = filas.select { |fila| fila.estado.in?(ESTADOS_MRR) }.sum(&:monto_mensual_centavos)

  def cobrado_mes = cobro(ingresos_por_mes.select { |ingreso| ingreso.mes == hoy.beginning_of_month })
  def cobrado_anio = cobro(ingresos_por_mes.select { |ingreso| ingreso.mes.year == hoy.year })

  # Implementación por cobrar (L): la suma de los saldos de cada empresa (un abono de más en una no resta en otra).
  def implementacion_por_cobrar_centavos = filas.sum(&:saldo_implementacion_centavos)

  # Empresas por estado, con los seis estados (incluido sin_control) aunque alguno tenga 0.
  def conteo_por_estado
    @conteo_por_estado ||= Suscripcion::ESTADOS.index_with(0).merge(filas.map(&:estado).tally)
  end

  # Los últimos 12 meses (el actual incluido), del más reciente al más viejo. El año en curso cabe completo en la
  # ventana, así que cobrado_mes y cobrado_anio salen de esta misma tabla y cuadran con ella.
  def ingresos_por_mes
    @ingresos_por_mes ||= begin
      desde = hoy.beginning_of_month << (MESES - 1)
      rango = desde..hoy.end_of_month
      suscripciones = sumas_por_mes(PagoSuscripcion, rango)
      implementaciones = sumas_por_mes(PagoImplementacion, rango)
      Array.new(MESES) { |i| hoy.beginning_of_month << i }.map do |mes|
        clave = mes.strftime("%Y-%m")
        IngresoMes.new(mes: mes, suscripciones_centavos: suscripciones.fetch(clave, 0),
                       implementaciones_centavos: implementaciones.fetch(clave, 0))
      end
    end
  end

  # "Requieren atención". De las empresas activas: suscripción que vence en 7 días o menos o ya venció (también una
  # prueba por terminar; no las suspendidas a mano), sin suscripción y sin admin activo. De todas: implementación con saldo.
  def requieren_atencion
    @requieren_atencion ||= filas.flat_map do |fila|
      activa = fila.empresa.activa
      [
        (:vence if activa && fila.suscripcion && !fila.suscripcion.suspendida_manual &&
                   fila.suscripcion.dias_para_vencer(hoy: hoy) <= Suscripcion::AVISO_DIAS),
        (:sin_suscripcion if activa && fila.suscripcion.nil?),
        (:saldo_implementacion if fila.saldo_implementacion_centavos.positive?),
        (:sin_admin if activa && fila.admins_activos.zero?)
      ].compact.map { |tipo| Aviso.new(fila: fila, tipo: tipo) }
    end
  end

  # Una fila por empresa (por razón social). estado: uno de Suscripcion::ESTADOS (texto o símbolo) filtra; otro valor
  # (o nil) no filtra.
  def filas(estado: nil)
    @filas ||= construir_filas
    estado = estado.to_s.to_sym if estado.present?
    estado.in?(Suscripcion::ESTADOS) ? @filas.select { |fila| fila.estado == estado } : @filas
  end

  private
    def cobro(ingresos)
      Cobro.new(suscripciones_centavos: ingresos.sum(&:suscripciones_centavos),
                implementaciones_centavos: ingresos.sum(&:implementaciones_centavos))
    end

    # { "2026-12" => centavos }. pagado_el es una fecha (texto YYYY-MM-DD en SQLite).
    def sumas_por_mes(modelo, rango)
      modelo.where(pagado_el: rango).group(Arel.sql("strftime('%Y-%m', pagado_el)")).sum(:monto_centavos)
    end

    def construir_filas
      suscripciones = Suscripcion.all.index_by(&:empresa_id)
      implementacion_pagada = PagoImplementacion.group(:empresa_id).sum(:monto_centavos)
      ultimos_pagos = [ PagoSuscripcion.group(:empresa_id).maximum(:pagado_el),
                        PagoImplementacion.group(:empresa_id).maximum(:pagado_el) ]
      tiendas_por_plan = ActsAsTenant.without_tenant { Tienda.group(:empresa_id, :plan).count } # sin_tenant: tiendas por plan de todas las empresas para la consola plataforma
      # Membresia no es tenant: se cuenta sin salir de nada. Solo membresías activas de usuarios activos.
      roles = Membresia.activas.joins(:usuario).merge(Usuario.activos).group(:empresa_id, :rol).count
      planes_por_empresa = por_empresa(tiendas_por_plan)
      roles_por_empresa = por_empresa(roles)

      Empresa.order(:razon_social).map do |empresa|
        suscripcion = suscripciones[empresa.id]
        planes = planes_por_empresa.fetch(empresa.id, {})
        de_la_empresa = roles_por_empresa.fetch(empresa.id, {})
        Fila.new(empresa: empresa, suscripcion: suscripcion, estado: Suscripcion.estado_de(suscripcion, hoy: hoy),
                 tiendas: planes.values.sum, planes: planes, usuarios_activos: de_la_empresa.values.sum,
                 admins_activos: de_la_empresa.fetch("admin", 0),
                 implementacion_pagada_centavos: implementacion_pagada.fetch(empresa.id, 0),
                 ultimo_pago_el: ultimos_pagos.filter_map { |pagos| pagos[empresa.id] }.max)
      end
    end

    # { [empresa_id, clave] => n } => { empresa_id => { clave => n } }
    def por_empresa(conteo)
      conteo.each_with_object({}) { |((empresa_id, clave), n), h| (h[empresa_id] ||= {})[clave] = n }
    end
end
