# Consola plataforma: registrar un abono a la implementación pactada (Suscripcion#registrar_abono!). Un pago único es
# un abono por el saldo completo. Si el abono se rechaza (pasa del saldo, monto mal escrito, fecha futura...) se vuelve
# a pintar la pestaña con lo escrito y el motivo.
class Plataforma::PagosImplementacionController < Plataforma::BaseController
  include Plataforma::PantallaImplementacion

  CAMPOS = %i[monto metodo referencia nota pagado_el ultimo_abono_visto].freeze

  around_action :con_tenant_de_la_empresa

  def create
    authorize [ :plataforma, PagoImplementacion ]
    @suscripcion = @empresa.suscripcion
    return redirect_to(plataforma_empresa_implementacion_path(@empresa), alert: SIN_SUSCRIPCION) unless @suscripcion

    datos = params.expect(abono: CAMPOS)
    @monto_texto = datos[:monto].to_s
    monto_centavos = Dinero.parse(@monto_texto)
    return rechazar(datos, "Escriba el monto del abono.") unless monto_centavos

    resultado = @suscripcion.registrar_abono!(
      monto_centavos: monto_centavos, metodo: datos[:metodo], referencia: datos[:referencia], nota: datos[:nota],
      pagado_el: fecha(datos[:pagado_el]), usuario: Current.usuario,
      ultimo_abono_visto: Integer(datos[:ultimo_abono_visto].presence, exception: false)
    )
    redirect_to plataforma_empresa_implementacion_path(@empresa), notice: aviso(resultado)
  rescue Dinero::Error => error
    rechazar(datos, error.message)
  rescue ActiveRecord::RecordInvalid => error
    raise unless error.record.is_a?(PagoImplementacion)

    @suscripcion.reload
    preparar_pantalla(abono: error.record, monto: @monto_texto)
    render "plataforma/implementaciones/show", status: :unprocessable_content
  end

  private
    def rechazar(datos, mensaje)
      abono = PagoImplementacion.new(metodo: datos[:metodo], referencia: datos[:referencia], nota: datos[:nota],
                                     pagado_el: fecha(datos[:pagado_el]))
      abono.errors.add(:base, mensaje)
      preparar_pantalla(abono: abono, monto: @monto_texto)
      render "plataforma/implementaciones/show", status: :unprocessable_content
    end

    def fecha(texto)
      Date.iso8601(texto.to_s)
    rescue Date::Error
      nil
    end

    def aviso(resultado)
      return "Ese abono ya estaba registrado (el formulario se envió dos veces): no se duplicó." if resultado.repetido?

      saldo = @suscripcion.reload.saldo_implementacion_centavos
      registrado = "Abono de #{Dinero.lempiras(resultado.abono.monto_centavos)} registrado."
      saldo.zero? ? "#{registrado} La implementación quedó pagada." : "#{registrado} Saldo pendiente: #{Dinero.lempiras(saldo)}."
    end
end
