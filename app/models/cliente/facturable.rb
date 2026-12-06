# Frente dueño: pos (docs/CONTRATOS.md). Aquí va lo que ese frente agrega a Cliente,
# para no editar app/models/cliente.rb (que es de la fundación).
#
# En la caja el cliente se escribe como un documento: RTN (14 dígitos) o identidad (13 dígitos).
#   Cliente.documento_de_venta("0801-1990-12345")  # => [:identidad, "0801199012345"]
#   Cliente.documento_de_venta("08019005123499")   # => [:rtn, "08019005123499"]
#   Cliente.documento_de_venta("")                 # => nil (consumidor final)
#   Cliente.con_rtn!("08019005123499", nombre: "Distribuidora, S.A.")  # lo busca o lo registra
module Cliente::Facturable
  extend ActiveSupport::Concern

  DIGITOS_RTN = 14
  DIGITOS_IDENTIDAD = 13

  class_methods do
    def documento_de_venta(texto)
      digitos = texto.to_s.gsub(/[\s-]/, "")
      return if digitos.empty?

      unless digitos.match?(/\A\d+\z/)
        raise Ventas::Error, "El RTN o la identidad del cliente solo lleva números (y guiones)."
      end

      case digitos.size
      when DIGITOS_RTN then [ :rtn, digitos ]
      when DIGITOS_IDENTIDAD then [ :identidad, digitos ]
      else
        raise Ventas::Error,
              "El RTN lleva #{DIGITOS_RTN} dígitos y la identidad #{DIGITOS_IDENTIDAD}; se escribieron #{digitos.size}."
      end
    end

    # El cliente con ese RTN en la empresa (tenant), o uno nuevo con ese nombre.
    def con_rtn!(rtn, nombre: nil)
      cliente = find_by(rtn: rtn)
      return cliente if cliente

      if nombre.to_s.strip.empty?
        raise Ventas::Error, "El RTN #{rtn} no está registrado: escriba el nombre o razón social del cliente."
      end

      create!(nombre: nombre.to_s.strip, rtn: rtn, tipo: :contribuyente)
    end
  end
end
