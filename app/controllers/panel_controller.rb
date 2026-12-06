# Panel de la empresa activa (frente reportes, docs/bosquejos/Main.dc.html). Lo ven todos los roles (ver_panel);
# cada bloque se pinta solo con su permiso: cifras de ventas con ver_ventas (admin y supervisor), productos bajo
# el mínimo con la política de existencias (ver_inventario y el módulo inventario; solo de las tiendas que lo
# tienen), avisos de CAI con ver_facturas y el turno propio con operar_caja_propia.
class PanelController < ApplicationController
  def show
    authorize :navegacion, :panel?
    @panel = Reportes::Panel.new(tiendas: Current.tiendas_permitidas, usuario: Current.usuario,
                                 tiendas_inventario: Current.membresia.tiendas_con_modulo(:inventario))
  end

  private
    def permite?(accion) = Permisos.permite?(Current.rol, accion)
    helper_method :permite?
end
