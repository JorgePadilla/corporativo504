# Ayudantes de prueba del frente inventario. Solo los incluyen las pruebas del frente
# (include InventarioPruebasHelper), para no ocupar nombres en las pruebas de otros frentes.
#
#   kardex!(bodegas(:centro), productos(:arroz), :compra, 10_000, costo_unit_centavos: 1_800)
#   existencia(bodegas(:centro), productos(:arroz))   # => milésimas (0 si no hay fila)
#   suma_kardex(bodegas(:centro), productos(:arroz))  # => suma de movimientos
module InventarioPruebasHelper
  def kardex!(bodega, producto, tipo, cantidad_milesimas, **opciones)
    con_tenant(bodega.empresa) do
      Inventario::Kardex.registrar!(bodega: bodega, producto: producto, tipo: tipo, cantidad_milesimas: cantidad_milesimas,
                                    referencia: opciones.delete(:referencia) || "PRUEBA", usuario: opciones.delete(:usuario),
                                    **opciones)
    end
  end

  def existencia(bodega, producto)
    sin_tenant { Existencia.where(bodega: bodega, producto: producto).pick(:cantidad_milesimas).to_i }
  end

  def suma_kardex(bodega, producto)
    sin_tenant { MovimientoInventario.where(bodega: bodega, producto: producto).sum(:cantidad_milesimas) }
  end
end
