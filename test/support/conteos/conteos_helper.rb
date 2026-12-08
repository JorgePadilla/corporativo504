# Ayudantes de prueba del frente conteos (include ConteosPruebasHelper).
#
#   conteo = abrir_conteo!(bodegas(:centro), usuarios(:bodeguero))
#   contar!(conteo, "7421000000017", veces: 3)       # tres lecturas de la pistola
#   cerrar_conteo!(conteo)
module ConteosPruebasHelper
  def abrir_conteo!(bodega, usuario, nota: nil)
    con_tenant(bodega.empresa) { ConteoInventario.create!(bodega: bodega, iniciado_por: usuario, nota: nota) }
  end

  def contar!(conteo, codigo, veces: 1, cantidad: nil)
    con_tenant(conteo.empresa) do
      lectura = Inventario::Conteo::Lectura.new(conteo)
      Array.new(veces) { lectura.sumar!(codigo: codigo, cantidad: cantidad) }.last
    end
  end

  def cerrar_conteo!(conteo)
    con_tenant(conteo.empresa) { Inventario::Conteo::Flujo.cerrar!(conteo) }
  end

  def lineas_de(conteo)
    sin_tenant { ConteoLinea.where(conteo_inventario_id: conteo.id).index_by(&:producto_id) }
  end
end
