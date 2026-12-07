# Frente servicios (clínica): productos `servicio` (sin stock) y su receta de insumos.
#
# Un servicio (consulta, limpieza) se factura como cualquier producto pero no lleva existencias: el kardex lo
# rechaza (Inventario::Kardex::SinStock). Al venderlo, Ventas::Cobrar registra el `consumo` de su receta.
#
# Reglas para cambiar entre bien y servicio (corren solo cuando cambia `servicio` en un producto ya guardado; los
# productos nuevos pueden ser lo que sean). Buscan que el kardex nunca quede a medias:
#   - Un bien no pasa a servicio si ya tiene movimientos de kardex o filas de existencias (su historial y su stock
#     quedarían colgados: nadie podría ajustarlos, trasladarlos ni anular sus ventas) ni si es insumo de alguna
#     receta (la venta del servicio que lo usa intentaría sacarle stock a un servicio).
#   - Un servicio no vuelve a ser bien si ya se facturó (sus facturas y notas no tienen kardex; al anularlas se
#     intentaría devolver stock que nunca salió) ni si tiene receta (quítela primero en "Receta").
# Si hay que cambiarlo de todos modos, se crea un producto nuevo con otro código y se desactiva el anterior.
#
# Un servicio no tiene stock mínimo: se guarda en 0 (así no sale en "bajo mínimo").
module Producto::Servicio
  extend ActiveSupport::Concern

  # Tope de filas de una receta: evita un formulario (y una venta) con cientos de movimientos por línea.
  RECETA_MAXIMA = 50

  included do
    before_save :servicio_sin_stock_minimo
    validate :cambio_entre_bien_y_servicio, if: -> { persisted? && will_save_change_to_servicio? }
  end

  # Costo de una unidad del servicio según su receta: Σ costo promedio del insumo × cantidad / 1000, redondeo medio
  # centavo hacia arriba (enteros). `items` permite pasar la receta ya cargada (con :insumo). Sin receta: 0.
  def costo_receta_centavos(items = receta_items.includes(:insumo))
    milesimas_por_centavo = items.sum { |item| item.insumo.costo_centavos * item.cantidad_milesimas }
    (milesimas_por_centavo + Cantidad::ESCALA / 2) / Cantidad::ESCALA
  end

  private
    def servicio_sin_stock_minimo
      self.stock_minimo_milesimas = 0 if servicio?
    end

    def cambio_entre_bien_y_servicio
      if servicio?
        if movimientos_inventario.exists? || existencias.exists?
          errors.add(:servicio, "no se puede marcar: el producto ya tiene movimientos de inventario. " \
                                "Cree el servicio como un producto nuevo")
        elsif usos_en_recetas.exists?
          errors.add(:servicio, "no se puede marcar: el producto es insumo de la receta de un servicio")
        end
      elsif FacturaItem.exists?(producto_id: id)
        errors.add(:servicio, "no se puede quitar: el servicio ya se facturó. Cree el producto como uno nuevo")
      elsif receta_items.exists?
        errors.add(:servicio, "no se puede quitar: el servicio tiene receta. Quítela primero")
      end
    end
end
