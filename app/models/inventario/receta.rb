# Editor de la receta de un servicio (frente servicios): lee las filas que escribió la persona y reemplaza la receta
# completa en una transacción (RecetaItem.reemplazar!).
#
#   receta = Inventario::Receta.new(servicio:, lineas: [ { insumo: "GUANTE-M", cantidad: "2" }, ... ])
#   receta.guardar # => true / false (errores en receta.errors, la receta guardada no cambia)
#
# Cada fila: `insumo` (código del producto, o su nombre exacto si es único) y `cantidad` por unidad del servicio
# (Cantidad.parse: "2", "0.5", máximo 3 decimales). Las filas vacías se ignoran (el editor siempre deja una);
# sin filas, la receta queda vacía (el servicio no gasta insumos).
# Reglas: el insumo existe en la empresa, no es un servicio, no se repite y está activo (un insumo que ya estaba en la
# receta y se desactivó después se acepta: se marca en el editor, ver RecetaItem::Receta); cantidad > 0 y dentro de
# Inventario::Limites; a lo más Producto::Servicio::RECETA_MAXIMA filas.
module Inventario
  class Receta
    include ActiveModel::Model

    Fila = Struct.new(:insumo_texto, :cantidad_texto, :insumo, :cantidad_milesimas, keyword_init: true)

    attr_reader :servicio, :filas

    validate :filas_validas

    # lineas: nil = la receta guardada (para editar); si no, lo que llegó del formulario.
    def initialize(servicio:, lineas: nil)
      @servicio = servicio
      @guardados = servicio.receta_items.includes(:insumo).order(:id).to_a
      @filas = lineas.nil? ? filas_guardadas : leer(lineas)
    end

    def guardar
      return false unless valid?

      RecetaItem.reemplazar!(servicio, filas.map { |fila| { insumo: fila.insumo, cantidad_milesimas: fila.cantidad_milesimas } })
      true
    rescue ActiveRecord::RecordInvalid => error
      errors.add(:base, error.record.errors.full_messages.to_sentence)
      false
    end

    # Insumos que ya estaban en la receta (para aceptar uno que se desactivó después).
    def insumo_guardado?(insumo) = @guardados.any? { |item| item.insumo_id == insumo.id }

    # Costo de una unidad del servicio con la receta guardada (centavos).
    def costo_centavos = servicio.costo_receta_centavos(@guardados)

    private
      def filas_guardadas
        @guardados.map do |item|
          Fila.new(insumo_texto: item.insumo.codigo, cantidad_texto: Cantidad.formatear(item.cantidad_milesimas),
                   insumo: item.insumo, cantidad_milesimas: item.cantidad_milesimas)
        end
      end

      def leer(lineas)
        crudas = lineas.filter_map do |linea|
          insumo_texto = linea[:insumo].to_s.strip
          cantidad_texto = linea[:cantidad].to_s.strip
          [ insumo_texto, cantidad_texto ] unless insumo_texto.empty? && cantidad_texto.empty?
        end
        # Pasado el tope no se busca nada (un formulario armado con miles de filas no hace miles de consultas).
        buscar = crudas.size <= Producto::Servicio::RECETA_MAXIMA
        crudas.map do |insumo_texto, cantidad_texto|
          Fila.new(insumo_texto: insumo_texto, cantidad_texto: cantidad_texto,
                   insumo: (buscar_insumo(insumo_texto) if buscar), cantidad_milesimas: leer_cantidad(cantidad_texto))
        end
      end

      # Por código exacto; si no, por nombre exacto (sin distinguir mayúsculas) cuando hay uno solo. Con el tenant
      # fijado: un código de otra empresa no se encuentra.
      def buscar_insumo(texto)
        return if texto.empty?

        Producto.find_by(codigo: texto) || begin
          por_nombre = Producto.where("LOWER(productos.nombre) = ?", texto.downcase).limit(2).to_a
          por_nombre.first if por_nombre.size == 1
        end
      end

      def leer_cantidad(texto)
        Cantidad.parse(texto)
      rescue ArgumentError
        nil
      end

      def filas_validas
        if filas.size > Producto::Servicio::RECETA_MAXIMA
          return errors.add(:base, "La receta tiene #{filas.size} insumos: el máximo es #{Producto::Servicio::RECETA_MAXIMA}.")
        end
        errors.add(:base, "#{servicio.nombre} no es un servicio: solo los servicios tienen receta.") unless servicio.servicio?

        vistos = {}
        filas.each.with_index(1) do |fila, numero|
          validar_insumo(fila, numero, vistos)
          validar_cantidad(fila, numero)
        end
      end

      def validar_insumo(fila, numero, vistos)
        insumo = fila.insumo
        if fila.insumo_texto.empty?
          errors.add(:base, "Fila #{numero}: escoja el insumo.")
        elsif insumo.nil?
          errors.add(:base, "Fila #{numero}: no hay un producto con el código “#{fila.insumo_texto}”.")
        elsif insumo.servicio?
          errors.add(:base, "Fila #{numero}: #{insumo.nombre} es un servicio; el insumo debe ser un producto con inventario.")
        elsif !insumo.activo? && !insumo_guardado?(insumo)
          errors.add(:base, "Fila #{numero}: #{insumo.nombre} está inactivo.")
        elsif vistos.key?(insumo.id)
          errors.add(:base, "Fila #{numero}: #{insumo.nombre} ya está en la fila #{vistos[insumo.id]}; sume las cantidades en una sola.")
        else
          vistos[insumo.id] = numero
        end
      end

      def validar_cantidad(fila, numero)
        if fila.cantidad_texto.empty?
          errors.add(:base, "Fila #{numero}: escriba la cantidad.")
        elsif fila.cantidad_milesimas.nil?
          errors.add(:base, "Fila #{numero}: la cantidad no es válida: use punto para los decimales (0.5), máximo 3 decimales.")
        elsif !fila.cantidad_milesimas.positive?
          errors.add(:base, "Fila #{numero}: la cantidad debe ser mayor que cero.")
        elsif Inventario::Limites.cantidad_excedida?(fila.cantidad_milesimas)
          errors.add(:base, "Fila #{numero}: la cantidad #{Inventario::Limites.mensaje_cantidad}.")
        end
      end
  end
end
