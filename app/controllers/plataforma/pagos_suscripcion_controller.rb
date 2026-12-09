# Consola plataforma: "Registrar pago" de la suscripción (formulario de la pestaña Suscripción). El monto va en dólares
# (Suscripcion.centavos_usd, sobre Dinero.parse: centavos INTEGER, nunca Float) y Suscripcion#registrar_pago! mueve
# pagado_hasta. El formulario lleva un token firmado por carga: un doble envío devuelve el pago ya registrado.
# Con un error se vuelve a pintar la pestaña con lo escrito (422).
class Plataforma::PagosSuscripcionController < Plataforma::BaseController
  CAMPOS = %i[monto meses metodo referencia nota pagado_el token].freeze

  before_action :cargar_empresa

  def create
    @suscripcion = @empresa.suscripcion
    authorize [ :plataforma, @suscripcion || Suscripcion ], :registrar_pago?
    unless @suscripcion
      return redirect_to(plataforma_empresa_suscripcion_path(@empresa), alert: "La empresa todavía no tiene suscripción.")
    end

    datos = params.expect(pago: CAMPOS)
    @token = datos[:token].to_s
    @monto_texto = datos[:monto].to_s
    @pago = PagoSuscripcion.new(suscripcion: @suscripcion, empresa: @empresa, meses: meses(datos[:meses]),
                                metodo: datos[:metodo], referencia: datos[:referencia].presence, nota: datos[:nota].presence,
                                pagado_el: fecha_iso(datos[:pagado_el]))
    problemas = leer_monto
    problemas[:meses] = "Los meses que cubre van de 1 a 24." if @pago.meses.nil?
    problemas[:pagado_el] = "Escriba la fecha del pago (día, mes y año)." if @pago.pagado_el.nil?
    return volver_al_formulario(problemas) if problemas.any?

    pago = @suscripcion.registrar_pago!(monto_centavos: @pago.monto_centavos, meses: @pago.meses, metodo: @pago.metodo,
                                        referencia: @pago.referencia, nota: @pago.nota, pagado_el: @pago.pagado_el,
                                        usuario: Current.usuario, token: @token)
    hasta = Reportes::Formato.fecha(@suscripcion.reload.pagado_hasta)
    aviso = if pago.previously_new_record?
      "Pago de #{Dinero.dolares(pago.monto_centavos)} registrado: pagado hasta el #{hasta}."
    else
      "Ese pago ya estaba registrado (doble envío): no se registró otra vez. Pagado hasta el #{hasta}."
    end
    redirect_to plataforma_empresa_suscripcion_path(@empresa), notice: aviso
  rescue Suscripcion::PagoRechazado => e
    @token = @suscripcion.token_pago # el formulario quedó viejo o no era válido: uno nuevo, con el historial a la vista
    volver_al_formulario(base: e.message)
  rescue ActiveRecord::RecordInvalid => e
    @pago.errors.merge!(e.record.errors)
    volver_al_formulario({})
  end

  private
    def leer_monto
      @pago.monto_centavos = Suscripcion.centavos_usd(@monto_texto)
      @pago.monto_centavos ? {} : { monto_centavos: "Escriba el monto del pago en dólares." }
    rescue ArgumentError => e
      { monto_centavos: e.message }
    end

    # problemas: { campo => mensaje } de lo que no se pudo leer del formulario; reemplazan los errores del modelo en
    # ese campo (un monto vacío no necesita también "no es un número").
    def volver_al_formulario(problemas)
      @pago.validate if @pago.errors.none?
      problemas.each do |campo, mensaje|
        @pago.errors.delete(campo)
        @pago.errors.add(:base, mensaje)
      end
      @pagos = @suscripcion.pagos.includes(:registrado_por).to_a
      render "plataforma/suscripciones/show", status: :unprocessable_content
    end

    # Meses que cubre: 1 a 24 (como pagos_suscripcion.meses); otra cosa es nil y el formulario lo dice.
    def meses(texto) = (Integer(texto, 10) if texto.to_s.match?(/\A\d{1,2}\z/))&.then { |n| n if n.between?(1, 24) }

    def fecha_iso(texto)
      Date.iso8601(texto.to_s)
    rescue Date::Error
      nil
    end
end
