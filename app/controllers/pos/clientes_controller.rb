# Busca un cliente por su RTN mientras el cajero lo escribe (JSON: { encontrado:, nombre: }).
# Solo los clientes de la empresa activa (tenant).
class Pos::ClientesController < Pos::BaseController
  def index
    authorize Cliente, :index?
    tipo, numero = begin
      Cliente.documento_de_venta(texto_param(:documento))
    rescue Ventas::Error
      nil
    end
    cliente = Cliente.find_by(rtn: numero) if tipo == :rtn

    render json: { encontrado: cliente.present?, nombre: cliente&.nombre }
  end
end
