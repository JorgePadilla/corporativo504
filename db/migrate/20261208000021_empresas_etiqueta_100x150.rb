# Etiqueta de 4"×6" (100×150 mm) para la impresora grande de la llantera (llantas premium). Solo amplía el CHECK:
# compatible con la versión anterior (los valores que había siguen valiendo).
class EmpresasEtiqueta100x150 < ActiveRecord::Migration[8.1]
  def up
    remove_check_constraint :empresas, name: "empresas_tamano_etiqueta"
    add_check_constraint :empresas, "tamano_etiqueta IN ('50x25','100x50','100x150')", name: "empresas_tamano_etiqueta"
  end

  def down
    remove_check_constraint :empresas, name: "empresas_tamano_etiqueta"
    add_check_constraint :empresas, "tamano_etiqueta IN ('50x25','100x50')", name: "empresas_tamano_etiqueta"
  end
end
