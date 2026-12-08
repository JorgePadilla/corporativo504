# Importación de productos desde un CSV (frente importar-productos). La misma clase hace la vista previa (analiza, no
# escribe) y la confirmación (vuelve a analizar contra la base de ese momento y guarda todo o nada).
#
#   importacion = Inventario::Importacion.new(texto:, bodegas: policy_scope(Bodega).activas, usuario: Current.usuario,
#                                             bodega_id: params[:bodega_id])
#   importacion.analizar        # vista previa: importacion.filas (estado, errores y avisos de cada una), .errores
#   importacion.valida?         # sin errores del archivo ni de ninguna fila
#   importacion.guardar         # => true / false; importacion.resultado => { "nuevos" => 3, "actualizados" => 1, ... }
#
# bodegas: las que la membresía puede usar (acts_as_tenant + BodegaPolicy::Scope), solo activas. Una bodega de otra
# empresa no está ahí: su nombre en el CSV o su id como bodega por omisión es un error, nunca se usa.
#
# Doble envío: la existencia inicial se registra solo para productos creados en esa misma transacción. La segunda
# confirmación vuelve a analizar dentro de su transacción (SQLite las serializa), encuentra los códigos ya creados y
# los trata como "sin cambios": no duplica el stock. Si aun así dos llegan a crear el mismo código, el índice único
# deshace la segunda.
module Inventario
  class Importacion
    REFERENCIA = "CARGA-INICIAL"
    NOTA = "Importación de productos (CSV)"

    # Las bodegas que se pueden usar, buscadas por nombre ("Bodega Centro") o por nombre con tienda
    # ("Bodega Centro · Tienda Centro") sin distinguir mayúsculas.
    class Bodegas
      attr_reader :por_omision

      def initialize(bodegas, por_omision)
        @lista = bodegas.to_a
        @por_omision = por_omision
      end

      # La bodega de una fila; si la celda está vacía, la escogida en el formulario. Anota el error si no hay.
      def buscar(nombre, errores)
        if nombre.blank?
          errores << "Para cargar existencia escriba la bodega o escoja una bodega en el formulario" unless por_omision
          return por_omision
        end

        clave = normalizar(nombre)
        encontradas = @lista.select { |bodega| normalizar(bodega.nombre_con_tienda) == clave }
        encontradas = @lista.select { |bodega| normalizar(bodega.nombre) == clave } if encontradas.empty?
        case encontradas.size
        when 1 then encontradas.first
        when 0
          errores << "La bodega #{nombre.inspect} no existe, está inactiva o no la puede usar"
          nil
        else
          errores << "Hay varias bodegas llamadas #{nombre.inspect}: escriba también la tienda " \
                     "(#{encontradas.first.nombre_con_tienda})"
          nil
        end
      end

      private
        def normalizar(texto) = texto.to_s.squish.downcase
    end

    attr_reader :errores, :avisos, :filas, :resultado, :usuario

    def initialize(texto:, bodegas:, usuario:, bodega_id: nil, error: nil)
      @texto = texto
      @bodegas_permitidas = bodegas
      @usuario = usuario
      @bodega_id = bodega_id.to_s.strip
      @errores = [ error ].compact
      @avisos = []
      @filas = []
    end

    # Lee el archivo subido; si no se puede, la importación queda con el error (la vista previa lo muestra).
    def self.desde_archivo(archivo, **opciones)
      new(texto: ImportacionCsv.texto(archivo), **opciones)
    rescue ImportacionCsv::Error => error
      new(texto: nil, error: error.message, **opciones)
    end

    def texto = @texto
    def bodega_id = bodega_por_omision&.id

    def bodega_por_omision
      return @bodega_por_omision if defined?(@bodega_por_omision)

      @bodega_por_omision = @bodega_id.match?(/\A\d{1,18}\z/) ? @bodegas_permitidas.find_by(id: @bodega_id.to_i) : nil
    end

    # Se puede llamar otra vez (guardar lo hace): relee bodegas y productos de la base.
    def analizar
      @filas = []
      @avisos = []
      remove_instance_variable(:@bodega_por_omision) if defined?(@bodega_por_omision)
      return self if errores.any? || @texto.nil?

      if @bodega_id.present? && bodega_por_omision.nil?
        errores << "La bodega escogida en el formulario no existe, está inactiva o no la puede usar"
      end
      lectura = ImportacionCsv.leer(@texto)
      avisos << "Se ignoran las columnas que no se conocen: #{lectura.ignoradas.join(", ")}" if lectura.ignoradas.any?
      @filas = lectura.filas.map { |fila| ImportacionFila.new(fila) }
      analizar_filas
      self
    rescue ImportacionCsv::Error => error
      errores << error.message
      self
    end

    def valida? = errores.empty? && filas.any? && filas.none?(&:error?)
    def con_error = filas.select(&:error?)

    def conteo
      filas.group_by(&:estado).transform_values(&:size).tap { |conteo| conteo.default = 0 }
    end

    # Todo o nada. Vuelve a analizar dentro de la transacción: lo que se guarda es lo que hay en la base ahora.
    def guardar
      @resultado = nil
      guardado = false
      ActiveRecord::Base.transaction do
        analizar
        raise ActiveRecord::Rollback unless valida?

        @resultado = escribir!
        guardado = true
      end
      guardado
    rescue ActiveRecord::RecordInvalid => error
      fallo("Fila con error al guardar: #{error.record.errors.full_messages.to_sentence}")
    rescue ActiveRecord::RecordNotUnique
      fallo("Otro usuario guardó productos con estos códigos al mismo tiempo: suba el archivo otra vez para ver cómo quedaron")
    rescue ArgumentError => error # bodega desactivada mientras tanto (Inventario::Kardex::BodegaInactiva)
      fallo(error.message)
    rescue ActiveModel::RangeError
      fallo("Un número es demasiado grande para guardarse")
    end

    private
      def fallo(mensaje)
        @resultado = nil
        errores << mensaje
        false
      end

      def analizar_filas
        codigos = filas.map(&:codigo).reject(&:empty?).uniq
        existentes = Producto.where(codigo: codigos).index_by(&:codigo)
        parecidos = Producto.where("lower(productos.codigo) IN (?)", codigos.map(&:downcase)).index_by { |p| p.codigo.downcase }
        bodegas = Bodegas.new(@bodegas_permitidas.reload, bodega_por_omision)
        vistas = {}

        filas.each do |fila|
          codigo = fila.codigo
          # Repetido sin distinguir mayúsculas: LL1 y ll1 serían dos productos que el escáner no distingue.
          fila.analizar!(existente: existentes[codigo], parecido: parecidos[codigo.downcase],
                         repetida_en: codigo.empty? ? nil : vistas[codigo.downcase], bodegas: bodegas)
          vistas[codigo.downcase] ||= fila.numero unless codigo.empty?
        end
      end

      def escribir!
        resultado = { "nuevos" => 0, "actualizados" => 0, "sin_cambios" => 0, "con_existencia" => 0 }
        filas.each do |fila|
          case fila.estado
          when :nuevo
            carga = fila.carga_existencia? # antes de guardar: después el producto ya no es nuevo
            fila.producto.save!(context: :inventario)
            resultado["nuevos"] += 1
            if carga
              cargar_existencia!(fila)
              resultado["con_existencia"] += 1
            end
          when :actualizar
            fila.producto.save!(context: :inventario)
            resultado["actualizados"] += 1
          else
            resultado["sin_cambios"] += 1
          end
        end
        resultado
      end

      # Entra como compra (no ajuste): así el costo promedio del producto nuevo queda en el costo de la fila.
      def cargar_existencia!(fila)
        Inventario::Kardex.registrar!(bodega: fila.bodega, producto: fila.producto, tipo: :compra,
                                      cantidad_milesimas: fila.existencia_milesimas, costo_unit_centavos: fila.costo_centavos,
                                      referencia: REFERENCIA, usuario: usuario, nota: NOTA)
      end
  end
end
