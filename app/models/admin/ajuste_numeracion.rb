# Ajustar la numeración de una caja a un CAI vigente que no continúa su serie (frente admin).
#
# Cuando el siguiente número de la caja no lo cubre ningún CAI vigente y el CAI vigente que sigue empieza después
# (p. ej. 1..300 agotado y el SAR otorgó 401..1400, o un CAI nuevo que se traslapa con uno vencido), la caja queda
# bloqueada (Facturacion::SaludCai :fuera_de_rango). El administrador mueve la serie a rango_inicial - 1 de ese CAI:
#
#   ajuste = Admin::AjusteNumeracion.new(rango)
#   ajuste.motivo     # => nil si se puede; si no, por qué (texto para el usuario)
#   ajuste.aplicar!   # => true si movió la serie (UPDATE condicionado al último número leído)
#   ajuste.resumen    # => texto para el flash (queda como constancia en el log)
#
# Solo hacia adelante, solo al primer CAI vigente que empieza después del siguiente número y solo si no hay
# documentos de la caja y tipo en el hueco. Los números del hueco que eran de un CAI autorizado (vencido o dado de
# baja) salen en el aviso del Art. 42 (Reportes::Sar::DocumentosNoUsados lo calcula de las facturas, no de la serie);
# los que no eran de ningún CAI no se avisan. Llamar con el tenant fijado.
class Admin::AjusteNumeracion
  attr_reader :rango

  # Rangos de la lista (con su último número por caja y tipo) que admiten el ajuste, sin consultar la base: la lista
  # muestra el botón y la acción vuelve a verificar todo, también los documentos del hueco.
  #   Admin::AjusteNumeracion.ajustables(rangos) { |rango| ultimo_numero }  # => Set de ids
  def self.ajustables(rangos, en: Date.current)
    rangos.group_by { |r| [ r.caja_id, r.tipo_documento ] }.each_with_object(Set.new) do |(_, del_grupo), ids|
      objetivo = objetivo(del_grupo, yield(del_grupo.first), en: en)
      ids << objetivo.id if objetivo
    end
  end

  # El CAI vigente al que se puede ajustar la serie (o nil): ninguno vigente cubre el siguiente número y es el primero
  # que empieza después de él.
  def self.objetivo(rangos, ultimo, en: Date.current)
    siguiente = SerieDocumento.inicio_tras_renovacion(ultimo + 1, rangos, en: en) || ultimo + 1
    vigentes = rangos.select { |r| r.activo? && !r.vencido?(en: en) }
    return if vigentes.any? { |r| r.cubre?(siguiente) }

    vigentes.select { |r| r.rango_inicial > siguiente }.min_by(&:rango_inicial)
  end

  def initialize(rango, en: Date.current)
    @rango = rango
    @fecha = en
    @ultimo = SerieDocumento.ultimo_numero(caja, rango.tipo_documento)
    @rangos = CaiRango.where(caja_id: rango.caja_id, tipo_documento: rango.tipo_documento).to_a
    @siguiente = SerieDocumento.siguiente_numero(caja, rango.tipo_documento, rangos: @rangos, ultimo: @ultimo, en: en)
  end

  def caja = rango.caja
  def identificador = caja.identificador(rango.tipo_documento)
  def desde = @siguiente
  def hasta = rango.rango_inicial - 1

  def motivo
    @motivo ||=
      if !rango.activo? || rango.vencido?(en: @fecha)
        "El rango CAI #{rango.rango_inicial} a #{rango.rango_final} no está vigente: no se puede ajustar la numeración a él."
      elsif @siguiente >= rango.rango_inicial
        "La numeración de #{caja.nombre} (#{identificador}) ya llega a este rango: el siguiente número es el #{@siguiente}."
      elsif self.class.objetivo(@rangos, @ultimo, en: @fecha) != rango
        "No hace falta ajustar la numeración de #{caja.nombre} (#{identificador}) a este rango: el siguiente número " \
          "(#{@siguiente}) lo cubre un CAI vigente o hay otro CAI vigente antes."
      elsif documentos_en_el_hueco.exists?
        "No se puede ajustar la numeración de #{caja.nombre} (#{identificador}): ya hay documentos entre el " \
          "#{desde} y el #{hasta}."
      end
  end

  def aplicar!
    return false if motivo

    serie = SerieDocumento.find_or_create_by!(caja_id: rango.caja_id, tipo_documento: rango.tipo_documento)
    movidas = SerieDocumento.where(id: serie.id, ultimo_numero: @ultimo).where.not(documentos_en_el_hueco.arel.exists)
                            .update_all([ "ultimo_numero = ?, updated_at = ?", hasta, Time.current ])
    @motivo = "La numeración de #{caja.nombre} (#{identificador}) cambió mientras tanto: revise y vuelva a intentarlo." if movidas.zero?
    movidas.positive?
  end

  def resumen
    "Numeración de #{caja.nombre} (#{identificador}) ajustada: el siguiente número pasa del #{desde} al " \
      "#{rango.rango_inicial} (CAI #{rango.cai}). Los números #{desde} a #{hasta} no se emitirán; los que eran de un " \
      "CAI vencido o dado de baja salen en el aviso de documentos no usados (Art. 42)."
  end

  private
    def documentos_en_el_hueco
      Factura.where(sesion_caja_id: SesionCaja.where(caja_id: rango.caja_id).select(:id), tipo_documento: rango.tipo_documento)
             .where(numero: format("%s-%08d", identificador, desde)..format("%s-%08d", identificador, hasta))
    end
end
