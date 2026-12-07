# Frente dueño: pos (docs/CONTRATOS.md). Aquí va lo que ese frente agrega a Pago,
# para no editar app/models/pago.rb (que es de la fundación).
#
# El pago de una venta cubre el total de la factura (monto = lo aplicado, siempre > 0).
# En efectivo guarda lo recibido y el vuelto (recibido = monto + vuelto); sin recibido se toma el exacto.
#
#   Pago.cobrar!(factura:, forma: :efectivo, efectivo_recibido_centavos: 50_000)
#   Pago.cobrar!(factura:, forma: :tarjeta, referencia: "Voucher 123456")
#   Pago.cobrar!(factura:, forma: :efectivo, token_cobro: "…")  # el token de la pantalla (idempotencia, ver Pago)
module Pago::Cobro
  extend ActiveSupport::Concern

  FORMAS_COBRO = { "efectivo" => "Efectivo", "tarjeta" => "Tarjeta", "transferencia" => "Transf.", "credito" => "Crédito" }.freeze

  class_methods do
    def cobrar!(factura:, forma:, efectivo_recibido_centavos: nil, referencia: nil, token_cobro: nil)
      forma = forma.to_s
      raise Ventas::Error, "Escoja la forma de pago." unless FORMAS_COBRO.key?(forma)

      monto = factura.total_centavos
      if forma == "efectivo"
        recibido = efectivo_recibido_centavos || monto
        if recibido.is_a?(Integer) && recibido > Pos::Monto::MAXIMO_CENTAVOS
          raise Ventas::Error, "El efectivo recibido pasa del máximo de #{Dinero.lempiras(Pos::Monto::MAXIMO_CENTAVOS)}."
        end
        unless recibido.is_a?(Integer) && recibido >= monto
          raise Ventas::Error,
                "El efectivo recibido (#{Dinero.lempiras(recibido.to_i)}) no alcanza para el total de #{Dinero.lempiras(monto)}."
        end
        create!(factura: factura, forma: forma, monto_centavos: monto, token_cobro: token_cobro,
                efectivo_recibido_centavos: recibido, vuelto_centavos: recibido - monto)
      else
        create!(factura: factura, forma: forma, monto_centavos: monto, token_cobro: token_cobro,
                referencia: referencia.to_s.strip.presence)
      end
    end
  end
end
