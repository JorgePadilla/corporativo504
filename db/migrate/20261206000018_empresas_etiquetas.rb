# Etiquetas de productos (prospecto llantera): cada empresa escoge el símbolo (QR o Code 128) y el tamaño del rollo.
# Solo agrega columnas con valor por defecto: compatible con la versión anterior.
class EmpresasEtiquetas < ActiveRecord::Migration[8.1]
  def change
    add_column :empresas, :formato_etiqueta, :string, null: false, default: "qr"
    add_column :empresas, :tamano_etiqueta, :string, null: false, default: "50x25"
    add_check_constraint :empresas, "formato_etiqueta IN ('qr','code128')", name: "empresas_formato_etiqueta"
    add_check_constraint :empresas, "tamano_etiqueta IN ('50x25','100x50')", name: "empresas_tamano_etiqueta"
  end
end
