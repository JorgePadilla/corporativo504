# Consola plataforma, pestaña "Implementación" de una empresa (frente plataforma-implementacion): el monto pactado en
# lempiras (pago único), sus notas, los abonos y el saldo pendiente. Los datos viven en la Suscripcion de la empresa:
# sin suscripción se muestra un estado vacío que lleva a crearla. Los abonos los registra
# Plataforma::PagosImplementacionController.
class Plataforma::ImplementacionesController < Plataforma::BaseController
  include Plataforma::PantallaImplementacion

  around_action :con_tenant_de_la_empresa
  before_action :autorizar
  before_action :exigir_suscripcion, only: %i[edit update]

  def show
    preparar_pantalla
  end

  def edit
    @pactado = monto_en_texto(@suscripcion.implementacion_centavos)
  end

  # El pactado no puede quedar por debajo de lo ya abonado (Suscripcion::Implementacion valida contra la base). La fila
  # se bloquea y se relee antes de asignar: un abono que entre mientras se edita cuenta para esa validación.
  def update
    datos = params.expect(implementacion: %i[pactado implementacion_notas])
    @pactado = datos[:pactado].to_s
    notas = datos[:implementacion_notas].to_s.strip.presence
    pactado_centavos, error = leer_pactado(@pactado)

    guardado = error.nil? && @suscripcion.with_lock do
      @suscripcion.assign_attributes(implementacion_centavos: pactado_centavos, implementacion_notas: notas)
      @suscripcion.save
    end

    if guardado
      redirect_to plataforma_empresa_implementacion_path(@empresa), notice: "Implementación actualizada."
    else
      @suscripcion.implementacion_notas = notas
      @suscripcion.errors.add(:base, error) if error
      render :edit, status: :unprocessable_content
    end
  end

  private
    def autorizar
      authorize [ :plataforma, :implementacion ]
      @suscripcion = @empresa.suscripcion
    end

    def exigir_suscripcion
      return if @suscripcion

      redirect_to plataforma_empresa_implementacion_path(@empresa), alert: SIN_SUSCRIPCION
    end

    # [centavos, nil] o [nil, mensaje]. Vacío no es 0: se pide escribirlo para no borrar el pactado por accidente.
    def leer_pactado(texto)
      centavos = Dinero.parse(texto)
      centavos ? [ centavos, nil ] : [ nil, "Escriba el monto pactado de la implementación (0 si todavía no se pacta)." ]
    rescue Dinero::Error => error
      [ nil, error.message ]
    end
end
