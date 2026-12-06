# Panel de la empresa activa (frente reportes, docs/bosquejos/Main.dc.html). Lo ven todos los roles (ver_panel);
# cada bloque se pinta solo con su permiso: cifras de ventas con ver_ventas (admin y supervisor), productos bajo
# el mínimo con ver_inventario, avisos de CAI con ver_facturas y el turno propio con operar_caja_propia.
class PanelController < ApplicationController
  def show
    authorize :navegacion, :panel?
    @panel = Reportes::Panel.new(tiendas: Current.tiendas_permitidas, usuario: Current.usuario)
  end

  private
    def permite?(accion) = Permisos.permite?(Current.rol, accion)
    helper_method :permite?
end
