# Consola plataforma (frente plataforma-panel): el panel de ingresos del super usuario (plataforma_root). Son los pagos
# de las empresas clientes a la plataforma, no sus ventas. Las consultas están en Plataforma::Panel.
class Plataforma::PanelController < Plataforma::BaseController
  def show
    authorize [ :plataforma, Empresa ], :index?
    @panel = Plataforma::Panel.new
  end
end
