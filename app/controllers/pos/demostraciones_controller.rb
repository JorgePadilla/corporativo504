# Ticket demo de entrenamiento (frente pos): imprime en 80 mm como una factura real sin registrar nada. El módulo
# demo lo activa la consola plataforma por tienda y Pos::VentaPolicy#demo? autoriza la impresión.
class Pos::DemostracionesController < Pos::BaseController
  before_action :cargar_caja

  def show
    autorizar_venta(:demo?)
    @ticket = Pos::DemoTicket.new(
      caja: @caja,
      numero: texto_param(:numero_demo),
      lineas: lineas_del_carrito!(verbo: "del demo")
    ).calcular!
    # Para el bloque #autorizacion del ticket: el CAI vigente real de la caja, igual que la factura.
    @estado_cai = Pos::EstadoCai.new(@caja)
    @autoimprimir = true
    render layout: "print"
  rescue Ventas::Error => error
    redirect_to pos_venta_path(@caja), alert: error.message
  end
end
