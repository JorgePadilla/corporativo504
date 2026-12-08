# Una fila del CSV de la importación de productos: lee los textos, decide si el producto es nuevo o se actualiza y
# junta los errores (bloquean toda la importación) y los avisos (solo informan). No escribe nada: lo guarda
# Inventario::Importacion.
#
# Reglas:
#   - codigo, nombre y precio son obligatorios; en un producto nuevo también el impuesto (15, 18 o exento: la tarifa la
#     decide el negocio con su contador, el sistema no la supone).
#   - Producto que ya existe (mismo código en la empresa): se actualizan nombre, medida, condición, categoría, precio,
#     impuesto y mínimo. Una celda vacía deja el valor que tenía. No se tocan la unidad, el costo ni la existencia.
#   - Existencia > 0 en un producto nuevo: entra como `compra` con referencia CARGA-INICIAL a la bodega de la fila (o la
#     escogida en el formulario), al costo de la fila, que tiene que ser mayor que 0 (de ahí sale el costo promedio).
module Inventario
  class ImportacionFila
    ISV = { "15" => "g15", "g15" => "g15", "18" => "g18", "g18" => "g18", "exento" => "exento", "exenta" => "exento" }.freeze
    CONDICIONES = { "nueva" => "nueva", "nuevo" => "nueva", "usada" => "usada", "usado" => "usada" }.freeze
    LARGO_MAXIMO = 120 # código, nombre y categoría

    attr_reader :numero, :valores, :errores, :avisos, :producto, :bodega, :existencia_milesimas, :costo_centavos

    def initialize(fila)
      @numero = fila.numero
      @valores = fila.valores
      @columnas_de_mas = fila.columnas_de_mas
      @errores = []
      @avisos = []
    end

    def codigo = texto("codigo")
    def nombre = texto("nombre")
    def texto(campo) = valores[campo].to_s.squish

    # :nuevo, :actualizar, :sin_cambios o :error
    def estado
      return :error if errores.any?
      return :nuevo if producto&.new_record?

      producto&.changed? ? :actualizar : :sin_cambios
    end

    def error? = estado == :error
    def carga_existencia? = estado == :nuevo && existencia_milesimas.to_i.positive?

    # existente: el producto de la empresa con ese código (o nil). parecido: otro con el mismo código en otras
    # mayúsculas. repetida_en: número de la fila anterior con el mismo código. bodegas: Inventario::Importacion::Bodegas.
    def analizar!(existente:, parecido:, repetida_en:, bodegas:)
      if @columnas_de_mas
        errores << "Trae más columnas que el encabezado: si un monto lleva coma de miles (1,750.50), enciérrelo entre " \
                   "comillas, guarde el archivo con punto y coma, o escríbalo sin coma (1750.50)"
      end
      revisar_codigo(repetida_en, existente, parecido)
      errores << "Falta el nombre" if nombre.empty?
      errores << "El nombre pasa de #{LARGO_MAXIMO} caracteres" if nombre.length > LARGO_MAXIMO

      atributos = leer_atributos(nuevo: existente.nil?)
      @existencia_milesimas = cantidad("existencia", "La existencia")
      @costo_centavos = monto("costo", "El costo")
      return if codigo.empty?

      @producto = existente || Producto.new(activo: true, servicio: false)
      existente ? actualizar(atributos) : crear(atributos, bodegas)
      validar_producto
    end

    private
      def revisar_codigo(repetida_en, existente, parecido)
        if codigo.empty?
          errores << "Falta el código"
        elsif codigo.length > LARGO_MAXIMO
          errores << "El código pasa de #{LARGO_MAXIMO} caracteres"
        elsif repetida_en
          errores << "El código #{codigo} está repetido en el archivo (fila #{repetida_en})"
        elsif existente.nil? && parecido
          errores << "Ya existe el código #{parecido.codigo} (#{parecido.nombre}) con otras mayúsculas: escríbalo igual"
        end
      end

      # Solo lo que trae la fila: una celda vacía no cambia nada en un producto que ya existe.
      def leer_atributos(nuevo:)
        atributos = { nombre: nombre.presence }
        atributos[:medida] = texto("medida").presence
        atributos[:categoria] = texto("categoria").presence
        errores << "La categoría pasa de #{LARGO_MAXIMO} caracteres" if atributos[:categoria].to_s.length > LARGO_MAXIMO
        atributos[:condicion] = opcion("condicion", CONDICIONES, "La condición", "nueva o usada")
        atributos[:tipo_isv] = opcion("isv", ISV, "El impuesto", "15, 18 o exento")
        atributos[:unidad] = unidad
        precio = monto("precio", "El precio")
        errores << "Falta el precio" if texto("precio").empty?
        atributos[:precio_centavos] = precio
        atributos[:stock_minimo_milesimas] = cantidad("minimo", "El mínimo")
        errores << "Falta el impuesto (15, 18 o exento)" if nuevo && texto("isv").empty?
        atributos
      end

      def crear(atributos, bodegas)
        producto.assign_attributes({ codigo: codigo, stock_minimo_milesimas: 0 }.merge(atributos.compact)
                                                                                .reverse_merge(unidad: "UND"))
        if costo_centavos && !existencia_milesimas.to_i.positive?
          avisos << "El costo no se guarda sin existencia: el costo promedio lo pone la primera compra"
        end
        return unless existencia_milesimas.to_i.positive?

        errores << "Para cargar existencia escriba el costo (mayor que 0): de ahí sale el costo promedio" unless costo_centavos.to_i.positive?
        @bodega = bodegas.buscar(texto("bodega"), errores)
      end

      def actualizar(atributos)
        if atributos[:unidad] && atributos[:unidad] != producto.unidad
          avisos << "La unidad no se cambia en un producto que ya existe (sigue en #{producto.unidad})"
        end
        if existencia_milesimas.to_i.positive?
          avisos << "La existencia no se carga en un producto que ya existe: use Compra o Ajuste"
        end
        avisos << "El costo no se cambia: lo lleva el kardex con las compras" if costo_centavos
        producto.assign_attributes(atributos.except(:unidad).compact)
      end

      def validar_producto
        return if producto.valid?(:inventario)

        producto.errors.each do |error|
          next if error.attribute == :codigo && error.type == :taken # ya avisado como "existente"
          next if %i[precio_centavos stock_minimo_milesimas].include?(error.attribute) && errores.any?

          errores << error.full_message
        end
      end

      def unidad
        valor = texto("unidad").upcase
        return if valor.empty?
        return valor if Producto::Inventariable::UNIDADES.include?(valor)

        errores << "La unidad #{valor.inspect} no se conoce: use UND o LB"
        nil
      end

      def opcion(campo, opciones, nombre_campo, validas)
        valor = texto(campo)
        return if valor.empty?

        opciones.fetch(valor.downcase.delete(" %")) do
          errores << "#{nombre_campo} #{valor.inspect} no se conoce: use #{validas}"
          nil
        end
      end

      # Lempiras → centavos (1,750.50 o 1750.50; con L opcional). nil si está vacío o no se pudo leer.
      def monto(campo, nombre_campo)
        valor = texto(campo)
        return if valor.empty?

        centavos = Inventario::Montos.centavos(valor)
        if Inventario::Limites.monto_excedido?(centavos)
          errores << "#{nombre_campo} #{Inventario::Limites.mensaje_monto}"
          return
        end
        centavos
      rescue ArgumentError
        errores << "#{nombre_campo} #{valor.inspect} no es un monto válido: use punto para los centavos (1750.50 o 1,750.50)"
        nil
      end

      # Cantidad → milésimas (2, 2.5, 1,234.5). nil si está vacía o no se pudo leer; no acepta negativos.
      def cantidad(campo, nombre_campo)
        valor = texto(campo)
        return if valor.empty?

        milesimas = Cantidad.parse(valor)
        if milesimas.negative?
          errores << "#{nombre_campo} no puede ser negativo"
        elsif Inventario::Limites.cantidad_excedida?(milesimas)
          errores << "#{nombre_campo} #{Inventario::Limites.mensaje_cantidad}"
        else
          return milesimas
        end
        nil
      rescue ArgumentError
        errores << "#{nombre_campo} #{valor.inspect} no es una cantidad válida: use punto para los decimales (2.5), máximo 3"
        nil
      end
  end
end
