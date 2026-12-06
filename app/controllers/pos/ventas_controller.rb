# Pantalla de venta de una caja: pos_venta_path(caja) → GET /pos/cajas/:caja_id (ruta congelada).
# Sin sesión abierta manda a abrir la caja (caja_abrir_path del frente caja, si ya existe).
# Después de cobrar, ?venta=<id> abre el panel "Venta lista" de esa factura.
class Pos::VentasController < Pos::BaseController
  before_action :cargar_caja

  def show
    autorizar_venta
    @sesion = @caja.sesion_abierta
    return caja_cerrada if @sesion.nil?

    preparar_pantalla
    @venta = venta_lista(texto_param(:venta))
  end

  private
    def caja_cerrada
      if (ruta = ruta_abrir_caja(@caja))
        redirect_to ruta, alert: "#{@caja.nombre} está cerrada: ábrala para empezar a vender."
      else
        render :cerrada
      end
    end

    # La factura recién cobrada en esta caja (y que el usuario puede ver); otra cualquiera se ignora.
    def venta_lista(id)
      return if id.blank?

      factura = Factura.factura.where(sesion_caja_id: @caja.sesiones_caja.select(:id)).includes(:pagos, items: :producto).find_by(id: id)
      factura if factura && policy(factura).show?
    end
end
