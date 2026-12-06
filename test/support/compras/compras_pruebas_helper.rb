# Ayudantes de prueba del frente compras (include ComprasPruebasHelper).
#
#   parametros_compra(bodega: bodegas(:centro), lineas: [ [ productos(:arroz), "10", "17.50" ] ], proveedor: "X")
#   # => { inventario_compra: { bodega_id:, proveedor:, referencia:, nota:, lineas: { "0" => {...} } } }
#   archivo_compra("factura.png", "image/png")          # Rack::Test::UploadedFile de test/fixtures/files/compras/
#   archivo_en_memoria("x" * 10, "foto.jpg", "image/jpeg")
module ComprasPruebasHelper
  def parametros_compra(bodega:, lineas:, proveedor: "Dental Depot", referencia: nil, nota: nil, foto: nil)
    filas = lineas.each_with_index.to_h do |(producto, cantidad, costo), indice|
      [ indice.to_s, { producto_id: producto.respond_to?(:id) ? producto.id.to_s : producto.to_s, cantidad: cantidad, costo: costo } ]
    end
    datos = { bodega_id: bodega.respond_to?(:id) ? bodega.id.to_s : bodega.to_s, proveedor: proveedor, referencia: referencia,
              nota: nota, lineas: filas }
    datos[:foto] = foto if foto
    { inventario_compra: datos }
  end

  def archivo_compra(nombre, tipo)
    Rack::Test::UploadedFile.new(Rails.root.join("test/fixtures/files/compras", nombre), tipo)
  end

  def archivo_en_memoria(contenido, nombre, tipo)
    archivo = Tempfile.new([ "compra", File.extname(nombre) ])
    archivo.binmode
    archivo.write(contenido)
    archivo.rewind
    Rack::Test::UploadedFile.new(archivo.path, tipo, original_filename: nombre)
  end
end
