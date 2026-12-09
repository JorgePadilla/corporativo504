# Consola plataforma: la suscripción de una empresa (control manual, docs/DECISIONES.md del 7 de diciembre de 2026).
# Pestaña "Suscripción": estado, vencimiento, mensualidad en USD, historial de pagos y el formulario "Registrar pago"
# (lo recibe Plataforma::PagosSuscripcionController). Suspender y reactivar solo marcan: nada se bloquea todavía.
# Suscripcion no es tenant: no hace falta con_tenant_de_la_empresa. cargar_empresa corre después de exigir_plataforma,
# así quien no es plataforma recibe 403 sin saber si la empresa existe.
class Plataforma::SuscripcionesController < Plataforma::BaseController
  DIAS_PRUEBA = 14
  MAXIMO_DIAS_PRUEBA = 365
  NOMBRES_METODO = { "transferencia" => "Transferencia", "deposito" => "Depósito", "efectivo" => "Efectivo", "otro" => "Otro" }.freeze

  before_action :cargar_empresa
  before_action :cargar_suscripcion, only: %i[edit update suspender reactivar]

  def show
    @suscripcion = @empresa.suscripcion
    authorize [ :plataforma, @suscripcion || Suscripcion ]
    return unless @suscripcion

    @pagos = @suscripcion.pagos.includes(:registrado_por).to_a
    @pago = PagoSuscripcion.new(meses: @suscripcion.ciclo_meses, pagado_el: Date.current, metodo: "transferencia")
    @token = @suscripcion.token_pago
    sugerido = @suscripcion.monto_mensual_centavos * @suscripcion.ciclo_meses
    @monto_texto = sugerido.positive? ? texto_usd(sugerido) : ""
  end

  def new
    authorize [ :plataforma, Suscripcion ], :create?
    return redirect_to(plataforma_empresa_suscripcion_path(@empresa), notice: "La empresa ya tiene suscripción.") if @empresa.suscripcion

    @suscripcion = Suscripcion.new(empresa: @empresa, ciclo_meses: 1)
    @dias_prueba = DIAS_PRUEBA.to_s
    @monto_texto = ""
  end

  def create
    authorize [ :plataforma, Suscripcion ], :create?
    return redirect_to(plataforma_empresa_suscripcion_path(@empresa), notice: "La empresa ya tiene suscripción.") if @empresa.suscripcion

    datos = params.expect(suscripcion: %i[dias_prueba monto_mensual ciclo_meses notas])
    @suscripcion = Suscripcion.new(empresa: @empresa, ciclo_meses: datos[:ciclo_meses], notas: datos[:notas].presence)
    @dias_prueba = datos[:dias_prueba].to_s
    @monto_texto = datos[:monto_mensual].to_s
    problemas = []
    dias = entero(@dias_prueba)
    if dias&.between?(0, MAXIMO_DIAS_PRUEBA)
      @suscripcion.prueba_hasta = Date.current + dias
    else
      problemas << "Los días de prueba van de 0 a #{MAXIMO_DIAS_PRUEBA}."
    end
    problemas << asignar_monto(@suscripcion, @monto_texto)

    if guardar(@suscripcion, problemas.compact)
      redirect_to plataforma_empresa_suscripcion_path(@empresa),
                  notice: "Suscripción creada: prueba hasta el #{Reportes::Formato.fecha(@suscripcion.prueba_hasta)}."
    else
      render :new, status: :unprocessable_content
    end
  rescue ActiveRecord::RecordNotUnique
    # Doble envío del alta: el primero ya la creó.
    redirect_to plataforma_empresa_suscripcion_path(@empresa), notice: "La empresa ya tiene suscripción."
  end

  def edit
    authorize [ :plataforma, @suscripcion ]
    @monto_texto = texto_usd(@suscripcion.monto_mensual_centavos)
  end

  def update
    authorize [ :plataforma, @suscripcion ]
    datos = params.expect(suscripcion: %i[prueba_hasta monto_mensual ciclo_meses notas])
    @monto_texto = datos.key?(:monto_mensual) ? datos[:monto_mensual].to_s : texto_usd(@suscripcion.monto_mensual_centavos)
    @suscripcion.ciclo_meses = datos[:ciclo_meses] if datos.key?(:ciclo_meses)
    @suscripcion.notas = datos[:notas].presence if datos.key?(:notas)
    problemas = []
    if datos.key?(:prueba_hasta)
      fecha = fecha_iso(datos[:prueba_hasta])
      if fecha || datos[:prueba_hasta].blank?
        @suscripcion.prueba_hasta = fecha
      else
        problemas << "La fecha de prueba hasta no es válida."
      end
    end
    problemas << asignar_monto(@suscripcion, @monto_texto) if datos.key?(:monto_mensual)

    if guardar(@suscripcion, problemas.compact)
      redirect_to plataforma_empresa_suscripcion_path(@empresa), notice: "Suscripción actualizada."
    else
      render :edit, status: :unprocessable_content
    end
  end

  # Suspender y reactivar fijan el valor (no lo alternan): repetir la petición no deshace la anterior.
  def suspender
    authorize [ :plataforma, @suscripcion ]
    marcar_suspendida(true, hecho: "Suscripción suspendida (solo queda marcada: no se bloquea nada).",
                            ya: "La suscripción ya estaba suspendida.")
  end

  def reactivar
    authorize [ :plataforma, @suscripcion ]
    marcar_suspendida(false, hecho: "Suscripción reactivada.", ya: "La suscripción no estaba suspendida.")
  end

  private
    def cargar_suscripcion
      @suscripcion = @empresa.suscripcion
      return if @suscripcion

      authorize [ :plataforma, Suscripcion ], :show?
      redirect_to plataforma_empresa_suscripcion_path(@empresa), alert: "La empresa todavía no tiene suscripción."
    end

    def marcar_suspendida(valor, hecho:, ya:)
      if @suscripcion.suspendida_manual == valor
        aviso = ya
      else
        @suscripcion.update!(suspendida_manual: valor)
        aviso = hecho
      end
      redirect_to plataforma_empresa_suscripcion_path(@empresa), notice: aviso
    end

    # Guarda si no hubo problemas al leer el formulario; si los hubo, junta esos con los errores del modelo.
    def guardar(suscripcion, problemas)
      return true if problemas.empty? && suscripcion.save

      suscripcion.validate
      problemas.each { |mensaje| suscripcion.errors.add(:base, mensaje) }
      false
    end

    # Asigna el monto mensual escrito en dólares. Devuelve el problema (texto) o nil.
    def asignar_monto(suscripcion, texto)
      centavos = Suscripcion.centavos_usd(texto)
      return "Escriba el monto mensual en dólares (0 si no paga mensualidad)." if centavos.nil?

      suscripcion.monto_mensual_centavos = centavos
      nil
    rescue ArgumentError => e
      e.message
    end

    def entero(texto) = (Integer(texto, 10) if texto.to_s.match?(/\A\d{1,4}\z/))

    def fecha_iso(texto)
      Date.iso8601(texto.to_s)
    rescue Date::Error
      nil
    end

    def texto_usd(centavos)
      enteros, fraccion = centavos.divmod(100)
      format("%d.%02d", enteros, fraccion)
    end
end
