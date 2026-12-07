module EtiquetasHelper
  # SVG del símbolo de la etiqueta (QR o Code 128, según la empresa). Si el formato no puede llevar el código
  # (Code 128 con ñ o tildes) devuelve el error, y la etiqueta muestra el aviso en vez de romper la página.
  def etiqueta_simbolo(empresa, codigo)
    Etiquetas::Simbolo.svg(empresa, codigo)
  rescue Etiquetas::Code128::CaracterNoValido => error
    error
  end
end
