# Frente dueño: fiscal (docs/CONTRATOS.md). Aquí va lo que ese frente agrega a SerieDocumento,
# para no editar app/models/serie_documento.rb (que es de la fundación).
#
# El contador lo usa Facturacion::InvoicehnSequence. Llamar con el tenant fijado.
module SerieDocumento::Numeracion
  extend ActiveSupport::Concern

  class_methods do
    # El último número consumido de la caja y tipo (0 si la serie aún no existe). No crea la serie.
    def ultimo_numero(caja, tipo_documento)
      where(caja: caja, tipo_documento: tipo_documento).pick(:ultimo_numero) || 0
    end

    # Avanza el contador y devuelve el número nuevo. Va dentro de la transacción de la emisión: el UPDATE
    # toma el candado de escritura antes de leer, y si la emisión falla el savepoint lo deshace.
    def avanzar!(caja, tipo_documento)
      serie = find_or_create_by!(caja: caja, tipo_documento: tipo_documento)
      where(id: serie.id).update_all([ "ultimo_numero = ultimo_numero + 1, updated_at = ?", Time.current ])
      where(id: serie.id).pick(:ultimo_numero)
    end
  end
end
