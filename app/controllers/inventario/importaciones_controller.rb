# Importar productos desde un CSV (solo admin: ProductoPolicy#importar?).
#   GET  new          formulario (archivo y bodega por omisión) y enlace a la plantilla
#   GET  plantilla    CSV de ejemplo
#   POST vista_previa analiza el archivo y muestra cada fila (nuevo, actualizar, sin cambios o error); no escribe nada
#   POST confirmar    vuelve a analizar y guarda todo o nada; redirige al resultado
#
# Entre la vista previa y la confirmación el CSV viaja en un campo oculto firmado (MessageVerifier) cuyo propósito
# lleva la empresa y el usuario: firmado en una empresa no sirve en otra ni para otro usuario, y vence en 2 horas.
module Inventario
  class ImportacionesController < BaseController
    VIGENCIA = 2.hours

    before_action :autorizar
    before_action :cargar_bodegas, except: %i[ resultado ]

    def new
    end

    def plantilla
      send_data Inventario::ImportacionCsv.plantilla(bodega: @bodegas.first&.nombre),
                filename: "plantilla-productos.csv", type: "text/csv; charset=utf-8", disposition: :attachment
    end

    def vista_previa
      archivo = params[:archivo]
      @importacion = Inventario::Importacion.desde_archivo(archivo.is_a?(ActionDispatch::Http::UploadedFile) ? archivo : nil,
                                                           **opciones_importacion(params[:bodega_id])).analizar
      @datos = firmar(@importacion) if @importacion.valida?
      render :vista_previa
    end

    def confirmar
      datos = verificar(params[:datos])
      unless datos
        redirect_to inventario_importar_productos_path, status: :see_other,
                    alert: "La vista previa venció o no es válida: suba el archivo otra vez."
        return
      end

      @importacion = Inventario::Importacion.new(texto: datos["texto"], **opciones_importacion(datos["bodega_id"]))
      if @importacion.guardar
        flash[:importacion] = @importacion.resultado
        redirect_to inventario_resultado_importar_productos_path, status: :see_other
      else
        render :vista_previa, status: :unprocessable_entity
      end
    end

    def resultado
      @resultado = flash[:importacion]
      redirect_to inventario_importar_productos_path unless @resultado.is_a?(Hash)
    end

    private
      def autorizar = authorize(Producto, :importar?)

      def cargar_bodegas
        @bodegas = bodegas_permitidas.activas.to_a
      end

      def opciones_importacion(bodega_id)
        { bodegas: bodegas_permitidas.activas, usuario: Current.usuario, bodega_id: bodega_id.is_a?(String) || bodega_id.is_a?(Integer) ? bodega_id : nil }
      end

      def verificador = Rails.application.message_verifier("inventario/importacion_productos")
      def proposito = "importacion-productos/#{Current.empresa.id}/#{Current.usuario.id}"

      # El texto va comprimido (un CSV de 2,000 filas baja de ~300 KB a ~60 KB) y firmado, no cifrado: es el mismo
      # archivo que la persona acaba de subir.
      def firmar(importacion)
        comprimido = Base64.strict_encode64(Zlib::Deflate.deflate(importacion.texto))
        verificador.generate({ "texto" => comprimido, "bodega_id" => importacion.bodega_id },
                             purpose: proposito, expires_in: VIGENCIA)
      end

      def verificar(datos)
        return unless datos.is_a?(String)

        contenido = verificador.verified(datos, purpose: proposito)
        return unless contenido.is_a?(Hash) && contenido["texto"].is_a?(String)

        texto = Zlib::Inflate.inflate(Base64.strict_decode64(contenido["texto"])).force_encoding(Encoding::UTF_8)
        { "texto" => texto, "bodega_id" => contenido["bodega_id"]&.to_s }
      rescue ArgumentError, Zlib::Error
        nil
      end
  end
end
