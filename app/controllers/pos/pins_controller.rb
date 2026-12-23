# Mi PIN de autorización: GET/PATCH /pos/pin. Cada admin o supervisor pone su propio PIN (4 a 6 dígitos) con su
# contraseña actual; nadie más lo ve ni lo cambia. Ver Usuario::PinAutorizacion.
class Pos::PinsController < ApplicationController
  before_action { authorize [ :pos, :pin ], (action_name == "show" ? :show? : :update?) }

  def show
    @usuario = Current.usuario
  end

  def update
    @usuario = Current.usuario
    datos = params.expect(usuario: %i[pin pin_confirmation clave_actual])
    if @usuario.authenticate(datos[:clave_actual].to_s).blank?
      @usuario.errors.add(:base, "La contraseña actual no es correcta.")
      return render :show, status: :unprocessable_content
    end

    @usuario.assign_attributes(pin: datos[:pin].to_s, pin_confirmation: datos[:pin_confirmation].to_s,
                               pin_intentos_fallidos: 0, pin_bloqueado_hasta: nil)
    if @usuario.save
      redirect_to pos_pin_path, notice: "Su PIN de autorización quedó guardado."
    else
      render :show, status: :unprocessable_content
    end
  end
end
