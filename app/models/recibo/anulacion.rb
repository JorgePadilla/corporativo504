# Anulación de un recibo pendiente (docs/DECISIONES.md, 22 de diciembre de 2026):
#
#   recibo.anular!(usuario:, motivo: "Se cobró dos veces")
#
# - Solo admin y supervisor (permiso `anular_recibos` de la membresía del usuario en la empresa del recibo). La
#   política (ReciboPolicy#anular?) además revisa la tienda de la membresía.
# - Solo un recibo `pendiente`: uno ya facturado se anula anulando su factura primero (el recibo vuelve a pendiente).
# - Devuelve el stock en la misma transacción, como Facturacion::Anulacion: kardex `anulacion` (+) por cada línea con
#   producto, en la bodega de la caja del recibo, y los `consumo` de las recetas de sus servicios (los que llevan la
#   referencia del recibo y no son de una orden de consumo) se revierten con `anulacion` (+).
# - El dinero: el recibo anulado deja de contar en el cuadre de su turno (v_cierre_sesion), igual que una factura
#   anulada. Si ese turno ya cerró, su cuadre guardado no cambia (docs/CONTRATOS.md).
# - El número queda usado (no se reutiliza). Todo rechazo llega como Ventas::Error.
module Recibo::Anulacion
  extend ActiveSupport::Concern

  def anular!(usuario:, motivo:)
    motivo = motivo.to_s.strip
    ActsAsTenant.with_tenant(empresa) do
      verificar_permiso_de_anulacion!(usuario)
      raise Ventas::Error, "Indique el motivo de la anulación." if motivo.empty?
      raise Ventas::Error, "El motivo de la anulación no puede pasar de #{self.class::MOTIVO_MAXIMO} caracteres." if motivo.length > self.class::MOTIVO_MAXIMO

      self.class.transaction do
        reload
        if estado_facturado?
          raise Ventas::Error, "El recibo #{referencia} ya se facturó (#{factura.numero}): anule primero la factura."
        end
        raise Ventas::Error, "El recibo #{referencia} ya está anulado." if estado_anulado?

        update!(estado: :anulado, anulado_at: Time.current, anulado_por: usuario, motivo_anulacion: motivo)
        devolver_stock_del_recibo!(usuario, motivo)
      end
      self
    end
  rescue ActiveRecord::RecordInvalid => error
    raise Ventas::Error, "No se pudo anular el recibo #{referencia}: #{error.record.errors.full_messages.to_sentence}"
  rescue Inventario::Kardex::BodegaInactiva => error
    raise Ventas::Error, "No se pudo anular el recibo #{referencia}: #{error.message}"
  end

  private
    def verificar_permiso_de_anulacion!(usuario)
      membresia = usuario && Membresia.find_by(usuario_id: usuario.id, empresa_id: empresa_id, activa: true)
      return if usuario&.activo? && membresia && Permisos.permite?(membresia.rol, :anular_recibos)

      raise Ventas::Error, "Solo un supervisor o un administrador puede anular recibos."
    end

    def devolver_stock_del_recibo!(usuario, motivo)
      bodega = caja.bodega
      lineas = items.includes(:producto).order(:id).to_a
      lineas.each do |item|
        next if item.producto.servicio? # sin stock: vuelven los insumos de su receta (abajo)

        Inventario::Kardex.registrar!(
          bodega: bodega, producto: item.producto, tipo: :anulacion, cantidad_milesimas: item.cantidad_milesimas,
          costo_unit_centavos: item.costo_unit_centavos, referencia: referencia, usuario: usuario,
          nota: "Anulación de recibo: #{motivo}"
        )
      end
      return unless lineas.any? { |item| item.producto.servicio? }

      MovimientoInventario.tipo_consumo.where(referencia: referencia, orden_consumo_id: nil)
                          .includes(:bodega, :producto).order(:id).each do |consumo|
        Inventario::Kardex.registrar!(
          bodega: consumo.bodega, producto: consumo.producto, tipo: :anulacion,
          cantidad_milesimas: -consumo.cantidad_milesimas, costo_unit_centavos: consumo.costo_unit_centavos,
          referencia: referencia, usuario: usuario, nota: "Anulación de recibo (receta): #{motivo}"
        )
      end
    end
end
