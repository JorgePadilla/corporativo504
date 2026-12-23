# Anula una Factura (01) o una Nota de Crédito (06) ya emitida (Art. 41 del Reglamento):
#
#   Facturacion::Anulacion.new(factura:, usuario:).anular!(motivo: "Error en la cantidad") # => Factura anulada
#
# - Solo admin y supervisor (permiso `anular_facturas` de la membresía del usuario en la empresa de la factura).
#   El controlador además autoriza con FacturaPolicy#anular? (tienda de la membresía).
# - El documento pasa por invoicehn (`Issuance#annul`): `documento` queda en la forma ANULADA, con motivo y
#   fecha; el número sigue consumido. Nada se borra.
# - Devuelve el stock en la misma transacción: kardex `anulacion` por cada línea con producto, en la bodega
#   de la caja de la factura. Factura: (+), la mercadería vuelve. Nota de crédito: (−), la devolución se revierte.
#   Un servicio no lleva stock: su línea no mueve el kardex. Lo que sí vuelve son los insumos que gastó su receta al
#   venderse: cada `consumo` con el número de la factura (y sin orden de consumo) se revierte con `anulacion` (+) por
#   la misma cantidad, en su bodega y a su costo. Se revierte lo que se registró, no la receta de hoy (pudo cambiar).
# - Una factura que salió de un recibo sin CAI (Ventas::FacturarRecibo) no mueve stock al anularse: el recibo vuelve a
#   `pendiente` (la mercadería salió con el recibo; vuelve si se anula el recibo, Recibo#anular!).
# - No pide sesión abierta: una factura de un turno ya cerrado también se anula (el cuadre guardado de ese
#   turno no cambia; el calculado sí, ver docs/CONTRATOS.md).
# - Una factura con notas de crédito emitidas no se anula: primero se anulan sus notas (si no, el stock que la
#   nota ya devolvió volvería dos veces).
# - Abre su propia transacción (todo o nada). Todo rechazo llega como Facturacion::Error.
class Facturacion::Anulacion
  attr_reader :factura, :usuario

  def initialize(factura:, usuario:)
    @factura = factura
    @usuario = usuario
  end

  def anular!(motivo:)
    motivo = motivo.to_s.strip
    ActsAsTenant.with_tenant(empresa) do
      verificar_permiso!
      raise Facturacion::Error, "Indique el motivo de la anulación." if motivo.empty?

      Factura.transaction do
        factura.reload
        verificar_documento!
        invoicehn.annul(factura.numero, reason: motivo, on: Date.current)
        factura.reload
        if (recibo = recibo_de_la_factura)
          recibo.volver_a_pendiente! # la mercadería y el dinero son del recibo: no se tocan
        else
          devolver_stock!(motivo)
        end
      end
      factura
    end
  rescue Invoicehn::Error => error
    raise Facturacion::Error, "No se pudo anular #{documento} #{factura.numero}: #{error.message}"
  rescue ActiveRecord::RecordInvalid => error
    raise Facturacion::Error, "No se pudo anular #{documento} #{factura.numero}: #{error.record.errors.full_messages.to_sentence}"
  rescue Inventario::Kardex::BodegaInactiva => error # el stock vuelve a la bodega de la caja
    raise Facturacion::Error, "No se pudo anular #{documento} #{factura.numero}: #{error.message}"
  end

  private
    def empresa = factura.empresa
    def documento = factura.nota_credito? ? "la nota de crédito" : "la factura"

    def verificar_permiso!
      membresia = usuario && Membresia.find_by(usuario_id: usuario.id, empresa_id: empresa.id, activa: true)
      return if membresia && Permisos.permite?(membresia.rol, :anular_facturas)

      raise Facturacion::Error, "Solo un supervisor o un administrador puede anular documentos."
    end

    def verificar_documento!
      raise Facturacion::Error, "#{documento.capitalize} #{factura.numero} ya está anulada." if factura.anulada?

      notas = factura.notas.emitida.pluck(:numero)
      return if notas.empty?

      raise Facturacion::Error,
            "La factura #{factura.numero} tiene notas de crédito emitidas (#{notas.join(", ")}): anúlelas primero."
    end

    def invoicehn
      store = Facturacion::InvoicehnStore.new(
        empresa: empresa, contexto: Facturacion::Contexto.new(sesion_caja: factura.sesion_caja, usuario: usuario)
      )
      Invoicehn::Issuance.new(store: store, sequence: Facturacion::InvoicehnSequence.new(empresa: empresa),
                              ledger: Facturacion::InvoicehnLedger.new)
    end

    # La factura salió de un recibo sin CAI (Ventas::FacturarRecibo): el recibo vuelve a pendiente para facturarlo de
    # nuevo (p. ej. con el RTN correcto) y el stock no se mueve: salió con el recibo y vuelve solo si se anula el recibo.
    def recibo_de_la_factura = (Recibo.find_by(factura_id: factura.id) if factura.factura?)

    # Factura: la mercadería vuelve a la bodega (+). Nota de crédito: lo que había devuelto sale otra vez (−).
    def devolver_stock!(motivo)
      signo = factura.nota_credito? ? -1 : 1
      bodega = factura.sesion_caja.caja.bodega
      items = factura.items.includes(:producto).where.not(producto_id: nil).order(:id).to_a
      items.each do |item|
        next if item.producto.servicio? # sin stock (Producto::Servicio no deja cambiar un servicio ya facturado)

        Inventario::Kardex.registrar!(
          bodega: bodega, producto: item.producto, tipo: :anulacion,
          cantidad_milesimas: signo * item.cantidad_milesimas, costo_unit_centavos: item.costo_unit_centavos,
          referencia: factura.numero, usuario: usuario, nota: "Anulación: #{motivo}"
        )
      end
      devolver_insumos!(motivo) if factura.factura? && items.any? { |item| item.producto.servicio? }
    end

    # Los insumos que gastaron las recetas de los servicios de la factura vuelven a su bodega (+).
    def devolver_insumos!(motivo)
      MovimientoInventario.tipo_consumo.where(referencia: factura.numero, orden_consumo_id: nil)
                          .includes(:bodega, :producto).order(:id).each do |consumo|
        Inventario::Kardex.registrar!(
          bodega: consumo.bodega, producto: consumo.producto, tipo: :anulacion,
          cantidad_milesimas: -consumo.cantidad_milesimas, costo_unit_centavos: consumo.costo_unit_centavos,
          referencia: factura.numero, usuario: usuario, nota: "Anulación (receta): #{motivo}"
        )
      end
    end
end
