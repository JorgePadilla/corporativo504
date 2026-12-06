# Frente compras (clínica): registro de una compra con varias líneas y su foto.
#
# La foto de la factura del proveedor es opcional: JPG, PNG, WEBP o PDF de hasta 10 MB. El tipo se decide por el
# contenido del archivo (sus primeros bytes), nunca por la extensión ni por lo que diga el navegador: un texto o un
# HTML renombrado a .jpg no pasa. Quien adjunta (Inventario::Compra) guarda el tipo detectado; esta validación es el
# respaldo del modelo.
#
#   Compra::Registro.tipo_de_archivo(io)   # => "image/png" | nil (si no es un tipo permitido)
#   compra.foto_imagen? / compra.foto_pdf?
#   Compra.recientes.del_proveedor("dental")
module Compra::Registro
  extend ActiveSupport::Concern

  FOTO_TIPOS = %w[image/jpeg image/png image/webp application/pdf].freeze
  FOTO_IMAGENES = %w[image/jpeg image/png image/webp].freeze
  FOTO_MAXIMO_BYTES = 10.megabytes

  included do
    scope :recientes, -> { order(created_at: :desc, id: :desc) }
    # Busca el texto dentro del nombre del proveedor (LIKE de SQLite; % y _ se buscan como letras).
    scope :del_proveedor, ->(texto) {
      texto = texto.to_s.strip
      texto.empty? ? all : where("compras.proveedor LIKE ? ESCAPE '\\'", "%#{sanitize_sql_like(texto)}%")
    }

    validate :foto_permitida
  end

  # Tipo MIME por el contenido (magia de Marcel, sin nombre ni tipo declarado). nil si no es uno de FOTO_TIPOS.
  def self.tipo_de_archivo(io)
    io.rewind if io.respond_to?(:rewind)
    tipo = Marcel::MimeType.for(io)
    io.rewind if io.respond_to?(:rewind)
    FOTO_TIPOS.include?(tipo) ? tipo : nil
  end

  def foto_imagen? = foto.attached? && FOTO_IMAGENES.include?(foto.blob.content_type)
  def foto_pdf? = foto.attached? && foto.blob.content_type == "application/pdf"

  private
    def foto_permitida
      return unless foto.attached?

      blob = foto.blob
      errors.add(:foto, "debe ser una imagen JPG, PNG o WEBP, o un PDF") unless FOTO_TIPOS.include?(blob.content_type)
      errors.add(:foto, "pesa más de 10 MB") if blob.byte_size.to_i > FOTO_MAXIMO_BYTES
    end
end
