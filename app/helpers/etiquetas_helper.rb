module EtiquetasHelper
  # SVG del símbolo de la etiqueta (QR o Code 128, según la empresa). Si el formato no puede llevar el código
  # (Code 128 con ñ o tildes) devuelve el error, y la etiqueta muestra el aviso en vez de romper la página.
  # El símbolo lleva solo el código del producto: nunca el costo ni el proveedor.
  def etiqueta_simbolo(empresa, codigo)
    Etiquetas::Simbolo.svg(empresa, codigo)
  rescue Etiquetas::Code128::CaracterNoValido => error
    error
  end

  # Costo promedio cifrado con la clave de la empresa ("MLIO"); nil sin clave o sin costo.
  def etiqueta_costo(empresa, producto)
    empresa.costo_en_clave(producto.costo_centavos) if producto.costo_centavos.to_i.positive?
  end
end
