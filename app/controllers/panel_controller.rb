# Panel de la empresa activa (frente reportes, docs/bosquejos/Main.dc.html). Lo ven todos los roles (ver_panel);
# cada bloque se pinta solo con su permiso: cifras de ventas con ver_ventas (admin y supervisor), productos bajo
# el mínimo con la política de existencias (ver_inventario y el módulo inventario; solo de las tiendas que lo
# tienen), avisos de CAI con ver_facturas y el turno propio con operar_caja_propia.
#
# Filtro por tienda (?tienda_id=): con más de una tienda activa permitida y ver_ventas, el panel se puede ver de una
# tienda o de todas. La tienda solo sale de Current.tiendas_permitidas: un id ajeno, de otra empresa o malformado se
# ignora y el panel queda en "Todas".
class PanelController < ApplicationController
  def show
    authorize :navegacion, :panel?
    @tiendas_filtro = tiendas_filtro
    @panel = Reportes::Panel.new(tiendas: Current.tiendas_permitidas, usuario: Current.usuario,
                                 tiendas_inventario: Current.membresia.tiendas_con_modulo(:inventario),
                                 tienda: @tiendas_filtro.find { |t| t.id.to_s == params[:tienda_id].to_s })
  end

  private
    def permite?(accion) = Permisos.permite?(Current.rol, accion)
    helper_method :permite?

    # Tiendas del selector: las activas permitidas, si son varias y el rol ve ventas. Vacío = sin selector.
    def tiendas_filtro
      return [] unless permite?(:ver_ventas)

      lista = Current.tiendas_permitidas.activas.order(:establecimiento).to_a
      lista.size > 1 ? lista : []
    end
end
