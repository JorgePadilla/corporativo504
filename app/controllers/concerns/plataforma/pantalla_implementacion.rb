# Lo que necesita la pestaña "Implementación" (app/views/plataforma/implementaciones/show): la pintan
# Plataforma::ImplementacionesController#show y, cuando un abono se rechaza, Plataforma::PagosImplementacionController.
module Plataforma::PantallaImplementacion
  extend ActiveSupport::Concern

  SIN_SUSCRIPCION = "La empresa todavía no tiene suscripción: créela primero para pactar la implementación."

  private
    # @abonos (más recientes primero), @ultimo_abono_visto (marca del doble envío, ver Suscripcion::Implementacion)
    # y el formulario del abono: el monto viene lleno con el saldo, así un pago único es un clic.
    def preparar_pantalla(abono: nil, monto: nil)
      return unless @suscripcion

      @abonos = @suscripcion.pagos_implementacion.includes(:registrado_por).to_a
      @ultimo_abono_visto = @abonos.map(&:id).max || 0
      @saldo = @suscripcion.saldo_implementacion_centavos
      @abono = abono || PagoImplementacion.new(metodo: "transferencia", pagado_el: Date.current)
      @monto_abono = monto || monto_en_texto(@saldo)
    end

    # 800000 => "8,000.00": lo que Dinero.parse vuelve a leer igual (el campo ya muestra la "L").
    def monto_en_texto(centavos) = Dinero.lempiras(centavos).delete_prefix("L ")
end
