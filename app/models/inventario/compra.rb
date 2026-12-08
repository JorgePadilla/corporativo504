# Compra a un proveedor con varias líneas (la factura completa) y, si se quiere, la foto de esa factura.
#
#   compra = Inventario::Compra.new(bodegas: policy_scope(Bodega), usuario: Current.usuario,
#                                   bodega_id: 1, proveedor: "Dental Depot", referencia: "F-001-778", nota: nil,
#                                   proveedor_id: 3,           # opcional: proveedor registrado y activo de la empresa
#                                   foto: archivo_subido,      # opcional: JPG, PNG, WEBP o PDF de hasta 10 MB
#                                   lineas: { "0" => { producto_id: 7, cantidad: "10", costo: "85.50" }, "1" => {...} })
#   compra.guardar    # => true / false (errores del encabezado en compra.errors; los de cada fila en linea.errors)
#   compra.registro   # => ::Compra guardada (con sus movimientos de kardex)
#   compra.repetida?  # => true si era un doble envío de una compra que ya se registró (no se registra otra)
#
# Proveedor: uno registrado (proveedor_id, activo y de la misma empresa que la bodega) o, sin él, el nombre como texto
# (compras anteriores a la tabla de proveedores). Con proveedor_id, el texto `proveedor` se llena con su nombre. Un
# proveedor_id que no se encuentra (de otra empresa, inactivo o mal escrito) es un error: nunca cae al texto.
#
# Atajo de una sola línea (pruebas y scripts): Inventario::Compra.new(..., producto_id:, cantidad:, costo:).
#
# Todo en una transacción: crea la ::Compra (con la foto) y un Inventario::Kardex.registrar!(tipo: :compra, compra:)
# por línea, que recalcula el costo promedio línea por línea. Si una línea falla no queda nada (ni compra, ni
# movimientos, ni foto). Las filas totalmente vacías se ignoran; hace falta al menos una línea.
# total_centavos = Σ round(cantidad × costo / 1000), redondeando el medio centavo hacia arriba.
module Inventario
  class Compra
    include ActiveModel::Model
    include ActiveModel::Attributes

    MAXIMO_LINEAS = 100
    # Una compra igual a otra de la misma persona registrada hace menos de esto es un doble envío.
    VENTANA_DOBLE_ENVIO = 2.minutes

    attribute :bodega_id, :string
    attribute :proveedor, :string
    attribute :proveedor_id, :string
    attribute :referencia, :string
    attribute :nota, :string

    attr_reader :usuario, :bodegas, :filas, :foto, :registro

    validates :proveedor, presence: true, length: { maximum: 120 }, unless: :proveedor_id_escrito?
    validates :referencia, length: { maximum: 120 }
    validates :nota, length: { maximum: 1_000 }
    validate :proveedor_registrado_valido, :bodega_valida, :foto_valida, :lineas_validas

    def initialize(bodegas:, usuario:, lineas: nil, foto: nil, producto_id: nil, cantidad: nil, costo: nil, **atributos)
      @bodegas = bodegas.activas
      @usuario = usuario
      @foto = foto.presence
      lineas = [ { producto_id:, cantidad:, costo: } ] if lineas.nil? && [ producto_id, cantidad, costo ].any?(&:present?)
      @filas = construir_filas(lineas)
      super(**atributos)
    end

    # Las filas con algo escrito, en el orden del formulario.
    def lineas = @lineas ||= filas.reject(&:vacia?)

    # Lo que se vuelve a mostrar si hay errores: las filas con algo escrito (o una vacía).
    def filas_para_mostrar = lineas.presence || [ CompraLinea.new ]

    def bodega
      return @bodega if defined?(@bodega)

      id = bodega_id.to_s.strip
      @bodega = id.match?(/\A\d{1,18}\z/) ? bodegas.find_by(id: id.to_i) : nil
    end

    # El proveedor registrado escogido: activo y de la empresa activa (acts_as_tenant), y de la empresa de la bodega
    # (también sin tenant, en scripts). Solo ids escritos como número.
    def proveedor_registrado
      return @proveedor_registrado if defined?(@proveedor_registrado)

      id = proveedor_id.to_s.strip
      encontrado = id.match?(/\A\d{1,18}\z/) ? Proveedor.activos.find_by(id: id.to_i) : nil
      encontrado = nil if encontrado && bodega && encontrado.empresa_id != bodega.empresa_id
      @proveedor_registrado = encontrado
    end

    def total_centavos = lineas.sum { |linea| linea.subtotal_centavos.to_i }

    def repetida? = @repetida == true

    def guardar
      return false unless valid?

      ActiveRecord::Base.transaction do
        if (anterior = doble_envio)
          @registro = anterior
          @repetida = true
          next
        end
        next unless referencia_libre?

        @registro = crear_compra!
        raise ActiveRecord::Rollback unless registrar_lineas!(@registro)
      end
      return true if repetida?

      if errors.any? || lineas.any? { |linea| linea.errors.any? }
        @registro = nil
        return false
      end
      true
    rescue ActiveRecord::RecordInvalid => error
      @registro = nil
      error.record.errors.full_messages.each { |mensaje| errors.add(:base, mensaje) }
      false
    rescue ActiveModel::RangeError
      @registro = nil
      errors.add(:base, "Un número es demasiado grande para guardarse")
      false
    end

    private
      def construir_filas(lineas)
        valores = lineas.respond_to?(:values) && !lineas.is_a?(Array) ? lineas.values : Array(lineas)
        valores.filter_map do |valor|
          next valor if valor.is_a?(CompraLinea)

          valor = valor.to_unsafe_h if valor.respond_to?(:to_unsafe_h)
          next unless valor.is_a?(Hash)

          valor = valor.symbolize_keys
          CompraLinea.new(producto_id: texto(valor[:producto_id]), cantidad: texto(valor[:cantidad]), costo: texto(valor[:costo]))
        end
      end

      # Un campo que llega como lista o hash (lineas[0][cantidad][]=1) no es texto: se trata como mal escrito.
      def texto(valor) = valor.is_a?(String) || valor.is_a?(Numeric) || valor.nil? ? valor&.to_s : "?"

      def proveedor_id_escrito? = !proveedor_id.to_s.strip.empty?

      # Con proveedor registrado, su nombre (lo que leen las compras viejas, el kardex y los filtros de texto).
      def proveedor_limpio = proveedor_registrado&.nombre || proveedor.to_s.strip
      def referencia_limpia = referencia.to_s.strip.presence
      def nota_limpia = nota.to_s.strip.presence

      def crear_compra!
        compra = ::Compra.new(bodega: bodega, usuario: usuario, proveedor: proveedor_limpio, proveedor_registrado: proveedor_registrado,
                              referencia: referencia_limpia, nota: nota_limpia, total_centavos: total_centavos)
        if foto
          compra.foto.attach(io: foto_io, filename: nombre_foto, content_type: @tipo_foto, identify: false,
                             metadata: { analyzed: true })
        end
        compra.save!
        compra
      end

      # Devuelve false (y deja el motivo en la fila) si el kardex rechaza una línea.
      def registrar_lineas!(compra)
        lineas.each_with_index do |linea, indice|
          Inventario::Kardex.registrar!(
            bodega: bodega, producto: linea.producto, tipo: :compra, cantidad_milesimas: linea.cantidad_milesimas,
            costo_unit_centavos: linea.costo_centavos, referencia: compra.referencia, usuario: usuario,
            proveedor: compra.proveedor, nota: compra.nota, compra: compra
          )
        rescue ActiveRecord::RecordInvalid, ArgumentError => error
          mensaje = error.is_a?(ActiveRecord::RecordInvalid) ? error.record.errors.full_messages.to_sentence : error.message
          linea.errors.add(:base, mensaje)
          errors.add(:base, "Línea #{indice + 1}: #{mensaje}")
          return false
        end
        true
      end

      # Doble envío: la misma persona ya registró, hace un momento, una compra idéntica (encabezado y líneas).
      def doble_envio
        candidatas = ::Compra.where(usuario: usuario, bodega: bodega, proveedor: proveedor_limpio, referencia: referencia_limpia,
                                    total_centavos: total_centavos, created_at: VENTANA_DOBLE_ENVIO.ago..)
        firma = firma_de(lineas.map { |linea| [ linea.producto.id, linea.cantidad_milesimas, linea.costo_centavos ] })
        candidatas.recientes.limit(5).find do |candidata|
          firma_de(candidata.movimientos.pluck(:producto_id, :cantidad_milesimas, :costo_unit_centavos)) == firma
        end
      end

      def firma_de(filas) = filas.sort

      # El número de factura de un proveedor se registra una sola vez por bodega (sin distinguir mayúsculas): evita
      # meter dos veces la misma factura. Otra bodega sí puede (una factura repartida entre dos bodegas).
      def referencia_libre?
        return true if referencia_limpia.nil?

        existente = ::Compra.where(bodega: bodega)
                            .where("LOWER(compras.proveedor) = LOWER(?) AND LOWER(compras.referencia) = LOWER(?)",
                                   proveedor_limpio, referencia_limpia).recientes.first
        return true unless existente

        errors.add(:referencia, "ya está registrada para #{existente.proveedor} " \
                                "(compra del #{I18n.l(existente.created_at, format: "%d/%m/%Y")})")
        false
      end

      def proveedor_registrado_valido
        return unless proveedor_id_escrito?

        errors.add(:proveedor_id, "no existe, está inactivo o es de otra empresa") if proveedor_registrado.nil?
      end

      def bodega_valida
        if bodega_id.to_s.strip.empty?
          errors.add(:bodega_id, :blank)
        elsif bodega.nil?
          errors.add(:bodega_id, "no existe, está inactiva o no la puede usar")
        end
      end

      def lineas_validas
        if lineas.empty?
          errors.add(:base, "Agregue al menos una línea con producto, cantidad y costo")
        elsif lineas.size > MAXIMO_LINEAS
          errors.add(:base, "Una compra lleva como máximo #{MAXIMO_LINEAS} líneas")
        else
          invalidas = lineas.each_with_index.reject { |linea, _| linea.valid? }
          invalidas.each do |linea, indice|
            linea.errors.full_messages.each { |mensaje| errors.add(:base, "Línea #{indice + 1}: #{mensaje}") }
          end
        end
      end

      def foto_valida
        return if foto.nil?

        unless foto.respond_to?(:read) && foto.respond_to?(:size) && foto.respond_to?(:original_filename)
          return errors.add(:foto, "no es un archivo")
        end

        if foto.size.to_i.zero?
          errors.add(:foto, "está vacía")
        elsif foto.size > ::Compra::Registro::FOTO_MAXIMO_BYTES
          errors.add(:foto, "pesa más de 10 MB")
        elsif (@tipo_foto = ::Compra::Registro.tipo_de_archivo(foto_io)).nil?
          errors.add(:foto, "debe ser una imagen JPG, PNG o WEBP, o un PDF (el archivo no es una imagen válida)")
        end
      end

      def foto_io = foto.respond_to?(:tempfile) ? foto.tempfile : foto

      # Nombre limpio y con la extensión del tipo real.
      def nombre_foto
        base = File.basename(foto.original_filename.to_s, ".*").gsub(/[^\p{L}\p{N}\-_ ]/, "").strip.first(80).presence || "factura"
        extension = { "image/jpeg" => "jpg", "image/png" => "png", "image/webp" => "webp", "application/pdf" => "pdf" }
        "#{base}.#{extension.fetch(@tipo_foto)}"
      end
  end
end
