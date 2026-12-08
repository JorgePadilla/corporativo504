# Estados de un conteo físico: abierto → cerrado → aplicado, o cancelado desde abierto o cerrado.
# Cada paso empieza con un UPDATE condicionado al estado de partida (WHERE estado = ...): un doble envío o dos
# personas a la vez no repiten el paso; el segundo recibe :sin_cambio (ya estaba hecho) o un Error.
#
#   Inventario::Conteo::Flujo.cerrar!(conteo)             # => :hecho | :sin_cambio
#   Inventario::Conteo::Flujo.aplicar!(conteo, usuario)   # => :hecho | :sin_cambio
#   Inventario::Conteo::Flujo.cancelar!(conteo)           # => :hecho | :sin_cambio
# Lanzan Inventario::Conteo::Error con el mensaje para la pantalla (p. ej. aplicar uno abierto, bodega inactiva).
module Inventario
  module Conteo
    module Flujo
      module_function

      # Cierra: cada producto con existencia en la bodega que no se contó queda con contado 0, y cada línea guarda la
      # existencia del sistema de ese momento (sistema_milesimas). Todo en una transacción.
      def cerrar!(conteo)
        ConteoInventario.transaction do
          ahora = Time.current
          cambiados = ConteoInventario.where(id: conteo.id, estado: "abierto")
                                      .update_all(estado: "cerrado", cerrado_at: ahora, updated_at: ahora)
          if cambiados.zero?
            conteo.reload
            return :sin_cambio if conteo.estado_cerrado?

            raise Error, "El conteo #{conteo.referencia} está #{estado_texto(conteo)}: ya no se puede cerrar."
          end

          agregar_no_contados!(conteo, ahora)
          guardar_existencia_del_sistema!(conteo, ahora)
        end
        conteo.reload
        :hecho
      end

      # Aplica: cada línea con diferencia es un ajuste de kardex (contado − sistema) con la referencia CONTEO-<id>.
      # Si un ajuste falla (bodega inactiva, producto convertido en servicio), no se aplica nada.
      def aplicar!(conteo, usuario)
        ConteoInventario.transaction do
          ahora = Time.current
          cambiados = ConteoInventario.where(id: conteo.id, estado: "cerrado")
                                      .update_all(estado: "aplicado", aplicado_at: ahora, aplicado_por_id: usuario.id,
                                                  updated_at: ahora)
          if cambiados.zero?
            conteo.reload
            return :sin_cambio if conteo.estado_aplicado?

            raise Error, "El conteo #{conteo.referencia} está #{estado_texto(conteo)}: solo se aplica un conteo cerrado."
          end

          bodega = Bodega.find(conteo.bodega_id)
          nota = "Conteo físico #{conteo.referencia}"
          ConteoLinea.where(conteo_inventario_id: conteo.id)
                     .where("conteo_lineas.contado_milesimas <> conteo_lineas.sistema_milesimas")
                     .includes(:producto).order(:id).each do |linea|
            Inventario::Kardex.registrar!(bodega: bodega, producto: linea.producto, tipo: :ajuste,
                                          cantidad_milesimas: linea.diferencia_milesimas, referencia: conteo.referencia,
                                          usuario: usuario, nota: nota)
          end
        end
        conteo.reload
        :hecho
      rescue ArgumentError => error # Kardex::BodegaInactiva, Kardex::SinStock: la transacción ya se deshizo
        conteo.reload
        raise Error, "No se aplicó el conteo: #{error.message}"
      end

      # Cancela sin tocar el inventario (desde abierto o cerrado).
      def cancelar!(conteo)
        cambiados = ConteoInventario.where(id: conteo.id, estado: %w[abierto cerrado])
                                    .update_all(estado: "cancelado", updated_at: Time.current)
        conteo.reload
        return :hecho if cambiados == 1
        return :sin_cambio if conteo.estado_cancelado?

        raise Error, "El conteo #{conteo.referencia} ya se aplicó: no se puede cancelar."
      end

      def agregar_no_contados!(conteo, ahora)
        contados = ConteoLinea.where(conteo_inventario_id: conteo.id).select(:producto_id)
        faltan = Existencia.joins(:producto).where(bodega_id: conteo.bodega_id, productos: { servicio: false })
                           .where.not(cantidad_milesimas: 0).where.not(producto_id: contados).pluck(:producto_id)
        return if faltan.empty?

        ConteoLinea.insert_all(faltan.map do |producto_id|
          { empresa_id: conteo.empresa_id, conteo_inventario_id: conteo.id, producto_id: producto_id,
            contado_milesimas: 0, created_at: ahora, updated_at: ahora }
        end, record_timestamps: false)
      end

      # Un solo UPDATE: la existencia de cada producto en la bodega del conteo (0 si nunca tuvo fila).
      def guardar_existencia_del_sistema!(conteo, ahora)
        ConteoLinea.where(conteo_inventario_id: conteo.id).update_all([ <<~SQL.squish, conteo.empresa_id, conteo.bodega_id, ahora ])
          sistema_milesimas = COALESCE((SELECT existencias.cantidad_milesimas FROM existencias
                                        WHERE existencias.empresa_id = ? AND existencias.bodega_id = ?
                                          AND existencias.producto_id = conteo_lineas.producto_id), 0),
          updated_at = ?
        SQL
      end

      def estado_texto(conteo) = I18n.t("inventario.conteos.estados.#{conteo.estado}").downcase

      private_class_method :agregar_no_contados!, :guardar_existencia_del_sistema!, :estado_texto
    end
  end
end
