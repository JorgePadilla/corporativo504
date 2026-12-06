# Ayudantes de prueba del frente servicios (clínica). Solo los incluyen sus pruebas (include ServiciosPruebasHelper).
#
#   guantes = insumo!("GUANTE-M", "Guantes de nitrilo (par)", costo: 500)
#   limpieza = servicio!("LIMP-01", "Limpieza dental", precio: 80_000, receta: { guantes => 2_000 })
#   entrada!(guantes, 10_000)                       # compra en Bodega Centro
#   stock_de(guantes)                               # => milésimas en Bodega Centro
module ServiciosPruebasHelper
  def insumo!(codigo, nombre, costo: 1_000, precio: 2_000, unidad: "UND", empresa: empresas(:principal), activo: true)
    con_tenant(empresa) do
      Producto.create!(codigo: codigo, nombre: nombre, unidad: unidad, precio_centavos: precio, costo_centavos: costo,
                       tipo_isv: "g15", activo: activo)
    end
  end

  def servicio!(codigo, nombre, precio: 50_000, receta: {}, empresa: empresas(:principal), tipo_isv: "exento")
    con_tenant(empresa) do
      servicio = Producto.create!(codigo: codigo, nombre: nombre, unidad: "UND", precio_centavos: precio, costo_centavos: 0,
                                  tipo_isv: tipo_isv, servicio: true)
      receta.each { |insumo, cantidad| RecetaItem.create!(producto: servicio, insumo: insumo, cantidad_milesimas: cantidad) }
      servicio
    end
  end

  def entrada!(producto, cantidad, bodega: bodegas(:centro), costo: nil)
    con_tenant(bodega.empresa) do
      Inventario::Kardex.registrar!(bodega: bodega, producto: producto, tipo: :compra, cantidad_milesimas: cantidad,
                                    costo_unit_centavos: costo, referencia: "Compra de prueba", usuario: usuarios(:admin))
    end
  end

  def stock_de(producto, bodega: bodegas(:centro))
    sin_tenant { Existencia.where(bodega: bodega, producto: producto).pick(:cantidad_milesimas).to_i }
  end

  def movimientos_de(referencia, empresa: empresas(:principal))
    con_tenant(empresa) { MovimientoInventario.where(referencia: referencia).order(:id).to_a }
  end
end
