# Lo que se escanea o se corrige en un conteo abierto. Se guarda en el servidor en cada lectura (una tableta que se
# cae no pierde nada) y varias personas pueden contar el mismo conteo a la vez:
#   sumar!  suma en SQL (INSERT ... ON CONFLICT DO UPDATE SET contado = contado + n), nunca lee-modifica-escribe.
#   fijar!  la corrección manual: deja la cantidad escrita (0 se permite).
# Cada escritura revisa, en la misma transacción, que el conteo siga abierto (UPDATE condicionado): una lectura que
# llega después de cerrar se rechaza.
#
#   lectura = Inventario::Conteo::Lectura.new(conteo)
#   lectura.sumar!(codigo: "LL2055516MI")                  # +1 unidad (1000 milésimas)
#   lectura.sumar!(codigo: "FRIJOL-LB", cantidad: "2.5")   # +2.5 (productos por libra)
#   lectura.sumar!(producto_id: 3, cantidad: "4")
#   lectura.fijar!(linea_id: 7, cantidad: "12")
# Lanza Inventario::Conteo::Error con el mensaje para la pantalla; una línea de otro conteo, RecordNotFound.
module Inventario
  module Conteo
    class Lectura
      UNIDAD = Cantidad::ESCALA # 1 unidad = 1000 milésimas

      Resultado = Data.define(:linea, :sumado)

      attr_reader :conteo

      def initialize(conteo)
        @conteo = conteo
      end

      def sumar!(codigo: nil, producto_id: nil, cantidad: nil)
        producto = producto_de(codigo, producto_id)
        milesimas = leer_cantidad(cantidad, vacia: UNIDAD, cero: false)

        linea = ConteoInventario.transaction do
          sigue_abierto!
          ahora = Time.current
          ConteoLinea.upsert(
            { empresa_id: conteo.empresa_id, conteo_inventario_id: conteo.id, producto_id: producto.id,
              contado_milesimas: milesimas, created_at: ahora, updated_at: ahora },
            unique_by: %i[conteo_inventario_id producto_id], record_timestamps: false,
            on_duplicate: Arel.sql("contado_milesimas = conteo_lineas.contado_milesimas + excluded.contado_milesimas, " \
                                   "updated_at = excluded.updated_at")
          )
          linea = ConteoLinea.includes(:producto).find_by!(conteo_inventario_id: conteo.id, producto_id: producto.id)
          if Inventario::Limites.cantidad_excedida?(linea.contado_milesimas)
            raise Error, "#{producto.nombre}: lo contado #{Inventario::Limites.mensaje_cantidad}."
          end
          linea
        end
        Resultado.new(linea: linea, sumado: milesimas)
      end

      def fijar!(linea_id:, cantidad:)
        milesimas = leer_cantidad(cantidad, vacia: nil, cero: true)
        ConteoInventario.transaction do
          sigue_abierto!
          linea = conteo.lineas.includes(:producto).find(linea_id)
          linea.update!(contado_milesimas: milesimas)
          linea
        end
      end

      private
        def sigue_abierto!
          tocados = ConteoInventario.where(id: conteo.id, estado: "abierto").update_all(updated_at: Time.current)
          raise Error, "El conteo #{conteo.referencia} ya no está abierto: no se pueden agregar lecturas." unless tocados == 1
        end

        def producto_de(codigo, producto_id)
          if codigo.is_a?(String) && codigo.strip.present?
            Producto.por_codigo(codigo) || raise(Error, motivo_codigo(codigo.strip))
          elsif producto_id.is_a?(String) || producto_id.is_a?(Integer)
            Producto.activos.con_stock.find_by(id: producto_id.to_s) ||
              raise(Error, "El producto no existe, está inactivo o es un servicio.")
          else
            raise Error, "Escanee un código o escoja un producto."
          end
        end

        # Por qué un código no se cuenta: no existe, es un servicio o está inactivo.
        def motivo_codigo(codigo)
          producto = Producto.where("lower(productos.codigo) = lower(?)", codigo).order(:id).first
          if producto.nil?
            "No hay un producto con el código #{codigo}."
          elsif producto.servicio?
            "#{producto.nombre} (#{producto.codigo}) es un servicio: no lleva inventario y no se cuenta."
          else
            "#{producto.nombre} (#{producto.codigo}) está inactivo: actívelo en Productos para contarlo."
          end
        end

        # Milésimas de lo escrito. vacia: lo que vale el campo vacío (nil = obligatorio). cero: si 0 se acepta.
        def leer_cantidad(texto, vacia:, cero:)
          texto = texto.strip if texto.is_a?(String)
          if texto.nil? || texto == ""
            return vacia unless vacia.nil?

            raise Error, "Escriba la cantidad contada."
          end
          raise Error, "La cantidad no es válida." unless texto.is_a?(String)

          milesimas = Cantidad.parse(texto)
          raise Error, "La cantidad no puede ser negativa." if milesimas.negative?
          raise Error, "La cantidad debe ser mayor que 0." if milesimas.zero? && !cero
          raise Error, "La cantidad #{Inventario::Limites.mensaje_cantidad}." if Inventario::Limites.cantidad_excedida?(milesimas)

          milesimas
        rescue ArgumentError => error
          raise Error, "La cantidad no es válida: #{error.message}"
        end
    end
  end
end
