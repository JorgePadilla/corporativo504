# Corrige una partida contabilizada con otra que la anula: mismas cuentas, debe y haber cambiados (Código de Comercio
# Art. 434: no se borra ni se tacha). Una partida se revierte una sola vez (índice único en revierte_partida_id) y una
# reversión no se revierte (se contabiliza la partida correcta de nuevo).
#
#   Contabilidad::Reversion.revertir!(partida, motivo: "Cuenta equivocada", usuario: Current.usuario)
module Contabilidad
  class Reversion
    def self.revertir!(partida, motivo:, usuario: nil, fecha: Reportes::Periodo.hoy)
      motivo = motivo.to_s.squish
      raise Error, "Escriba el motivo de la reversión." if motivo.blank?
      raise Error, "Solo se revierte una partida contabilizada que no sea una reversión." unless partida.revertible?

      lineas = partida.lineas.map do |linea|
        { cuenta: linea.cuenta_contable, debe: linea.haber_centavos, haber: linea.debe_centavos, tienda: linea.tienda,
          descripcion: linea.descripcion, cliente: linea.cliente, proveedor: linea.proveedor }
      end
      Asiento.contabilizar!(fecha: [ fecha, partida.fecha ].max, tipo: "reversion", revierte_partida: partida,
                            usuario: usuario, tienda: partida.tienda,
                            concepto: "Reversión de la partida #{partida.numero_visible}: #{motivo}".truncate(500),
                            lineas: lineas)
    rescue ActiveRecord::RecordNotUnique
      raise Error, "La partida #{partida.numero_visible} ya fue revertida."
    end
  end
end
