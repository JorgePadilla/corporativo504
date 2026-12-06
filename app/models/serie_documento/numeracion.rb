# Frente dueño: fiscal (docs/CONTRATOS.md). Aquí va lo que ese frente agrega a SerieDocumento,
# para no editar app/models/serie_documento.rb (que es de la fundación).
#
# El contador lo usa Facturacion::InvoicehnSequence. Llamar con el tenant fijado.
#
# Renovación del CAI: cuando el CAI que cubre el siguiente número vence (o se da de baja) con números sin usar, el SAR
# otorga el rango que sigue (p. ej. 1..1000 vence en la 800 y llega 1001..2000). Los números 801..1000 se informan
# como no usados (Art. 42, Reportes::Sar::DocumentosNoUsados) y la serie salta al inicio del CAI vigente al emitir el
# siguiente documento, dentro del mismo savepoint de la emisión. Solo salta hacia adelante y solo si el CAI vigente
# empieza después del rango muerto que contiene el siguiente número (un CAI que se traslapa con él no es la
# renovación: ahí la caja sigue bloqueada y el aviso pide ajustar la numeración, Admin::AjusteNumeracion).
module SerieDocumento::Numeracion
  extend ActiveSupport::Concern

  class_methods do
    # El último número consumido de la caja y tipo (0 si la serie aún no existe). No crea la serie.
    def ultimo_numero(caja, tipo_documento)
      where(caja: caja, tipo_documento: tipo_documento).pick(:ultimo_numero) || 0
    end

    # El número que se emitirá a continuación (con el salto de la renovación del CAI, si toca). No escribe nada.
    # `rangos` y `ultimo` permiten pasar lo ya cargado (Facturacion::Precarga).
    def siguiente_numero(caja, tipo_documento, rangos: nil, ultimo: nil, en: Date.current)
      numero = (ultimo || ultimo_numero(caja, tipo_documento)) + 1
      rangos ||= CaiRango.where(caja: caja, tipo_documento: tipo_documento).to_a
      inicio_tras_renovacion(numero, rangos, en: en) || numero
    end

    # Avanza el contador y devuelve el número nuevo. Va dentro de la transacción de la emisión: el UPDATE
    # toma el candado de escritura antes de leer, y si la emisión falla el savepoint lo deshace.
    def avanzar!(caja, tipo_documento)
      serie = find_or_create_by!(caja: caja, tipo_documento: tipo_documento)
      where(id: serie.id).update_all([ "ultimo_numero = ultimo_numero + 1, updated_at = ?", Time.current ])
      numero = where(id: serie.id).pick(:ultimo_numero)
      inicio = inicio_tras_renovacion(numero, CaiRango.where(caja: caja, tipo_documento: tipo_documento).to_a)
      return numero unless inicio

      where(id: serie.id).update_all(ultimo_numero: inicio, updated_at: Time.current)
      inicio
    end

    # Inicio del CAI vigente que renueva al rango muerto (vencido o dado de baja) que contiene `numero`, o nil si no
    # hay que saltar: `numero` ya lo cubre un CAI vigente, no está en ningún rango muerto, o ningún CAI vigente empieza
    # después de ese rango.
    def inicio_tras_renovacion(numero, rangos, en: Date.current)
      vigentes, muertos = rangos.partition { |rango| rango.activo? && !rango.vencido?(en: en) }
      return if vigentes.any? { |rango| rango.cubre?(numero) }

      muerto = muertos.select { |rango| rango.cubre?(numero) }.max_by(&:rango_final)
      return if muerto.nil?

      vigentes.map(&:rango_inicial).select { |inicio| inicio > muerto.rango_final }.min
    end
  end
end
