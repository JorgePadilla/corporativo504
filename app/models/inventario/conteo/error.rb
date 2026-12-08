# Error de un conteo físico con un mensaje en español para mostrar al usuario (código desconocido, conteo ya cerrado,
# cantidad no válida, bodega inactiva al aplicar...).
module Inventario
  module Conteo
    class Error < StandardError; end
  end
end
