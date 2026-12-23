# Contabilizar una partida en borrador: cuadra (debe = haber > 0, al menos dos líneas), su mes está abierto (se crea si
# no existe) y queda con la hora y la huella de sus líneas. Después no cambia. La base repite los controles con el
# trigger partidas_contabilizar; si algo se escapara aquí, el trigger lo rechaza igual.
module Partida::Contabilizacion
  extend ActiveSupport::Concern

  def contabilizar!(ahora: Time.current)
    raise Contabilidad::Error, "La partida ya está contabilizada." if estado_contabilizada?

    transaction do
      lineas.reload
      raise Contabilidad::Error, "La partida necesita al menos dos líneas." if lineas.size < 2
      raise Contabilidad::Descuadre.new(debe: total_debe, haber: total_haber) unless cuadra?

      periodo = PeriodoContable.para!(fecha)
      raise Contabilidad::Error, "#{periodo.nombre} está cerrado: no se contabiliza en ese mes." if periodo.estado_cerrado?

      update!(estado: "contabilizada", contabilizada_at: ahora, huella: huella_de_lineas)
    end
    self
  rescue ActiveRecord::StatementInvalid => error
    raise Contabilidad::Error, mensaje_de_la_base(error)
  end

  # Resumen de las líneas (cuenta, debe, haber, tienda): la fase 2 la compara con las líneas recalculadas desde el origen.
  def huella_de_lineas
    texto = lineas.map { |l| [ l.cuenta_contable_id, l.debe_centavos, l.haber_centavos, l.tienda_id ].join(":") }.sort.join("|")
    Digest::SHA256.hexdigest(texto)
  end

  private
    def mensaje_de_la_base(error)
      motivo = error.message.dup.force_encoding(Encoding::UTF_8).scrub[/partida: [^\n(]+/] # SQLite lo da en BINARY
      motivo ? "La base rechazó la partida (#{motivo.strip})." : "La base rechazó la partida."
    end
end
