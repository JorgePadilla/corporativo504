# Recibo sin CAI convertible a factura (docs/DECISIONES.md, 22 de diciembre de 2026).
# - recibos: comprobante interno de venta con su propio correlativo por caja (no es documento fiscal). Se cobra al
#   emitirlo (efectivo, tarjeta o transferencia: el pago va en sus columnas, una forma por recibo como la venta) y
#   descuenta inventario. Un recibo se convierte en una sola Factura (01) con CAI: factura_id (único).
# - recibo_items: las líneas tal como se cobraron (descripción, tarifa, precio, descuento y costo): la factura sale
#   de aquí, no del catálogo del día en que se convierte.
# - v_cierre_sesion: el efectivo, la tarjeta y la transferencia del turno suman los recibos cobrados en él (no
#   anulados). La factura que sale de un recibo lleva un pago (para los reportes fiscales por forma de pago) que el
#   cuadre NO cuenta: ese dinero ya se contó en el turno del recibo. Columnas nuevas al final (recibos, recibos_centavos);
#   las de antes quedan iguales.
class CreateRecibos < ActiveRecord::Migration[8.1]
  def up
    create_table :recibos do |t|
      t.references :empresa, null: false, foreign_key: true, index: false
      t.references :tienda, null: false, foreign_key: true, index: false
      t.references :caja, null: false, foreign_key: true, index: false
      t.references :sesion_caja, null: false, foreign_key: { to_table: :sesiones_caja }
      t.references :usuario, null: false, foreign_key: true
      t.references :cliente, foreign_key: true
      t.references :factura, foreign_key: true, index: false
      t.integer :numero, null: false
      t.string :referencia, null: false # "R-000-001-00000001": la del kardex y la del papel (no cambia)
      t.string :estado, null: false, default: "pendiente"
      t.string :cliente_nombre, null: false, default: "CONSUMIDOR FINAL"
      t.string :cliente_rtn
      t.string :cliente_identidad
      t.integer :subtotal_exento_centavos, null: false, default: 0
      t.integer :subtotal_exonerado_centavos, null: false, default: 0
      t.integer :subtotal_g15_centavos, null: false, default: 0
      t.integer :subtotal_g18_centavos, null: false, default: 0
      t.integer :isv15_centavos, null: false, default: 0
      t.integer :isv18_centavos, null: false, default: 0
      t.integer :descuento_centavos, null: false, default: 0
      t.integer :total_centavos, null: false
      t.string :forma, null: false
      t.integer :efectivo_recibido_centavos
      t.integer :vuelto_centavos
      t.string :referencia_pago
      t.string :token_cobro
      t.references :descuento_autorizado_por, foreign_key: { to_table: :usuarios }
      t.integer :descuento_porcentaje
      t.datetime :facturado_at
      t.datetime :anulado_at
      t.references :anulado_por, foreign_key: { to_table: :usuarios }
      t.string :motivo_anulacion
      t.timestamps

      t.index %i[caja_id numero], unique: true
      t.index %i[empresa_id referencia], unique: true
      t.index %i[empresa_id token_cobro], unique: true, where: "token_cobro IS NOT NULL", name: "idx_recibos_token_cobro"
      t.index %i[tienda_id estado created_at], name: "idx_recibos_tienda_estado_fecha"
      t.index :factura_id, unique: true, where: "factura_id IS NOT NULL", name: "idx_recibos_factura_unica"
      t.check_constraint "numero > 0", name: "recibos_numero_positivo"
      t.check_constraint "estado IN ('pendiente','facturado','anulado')", name: "recibos_estado"
      t.check_constraint "(estado = 'facturado') = (factura_id IS NOT NULL)", name: "recibos_facturado_con_factura"
      t.check_constraint "estado <> 'anulado' OR anulado_at IS NOT NULL", name: "recibos_anulado_con_fecha"
      t.check_constraint "forma IN ('efectivo','tarjeta','transferencia')", name: "recibos_forma"
      t.check_constraint <<~SQL.squish, name: "recibos_efectivo_y_vuelto"
        (forma = 'efectivo' AND efectivo_recibido_centavos IS NOT NULL AND vuelto_centavos IS NOT NULL
          AND vuelto_centavos >= 0 AND efectivo_recibido_centavos = total_centavos + vuelto_centavos)
        OR (forma <> 'efectivo' AND efectivo_recibido_centavos IS NULL AND vuelto_centavos IS NULL)
      SQL
      t.check_constraint "cliente_rtn IS NULL OR length(cliente_rtn) = 14", name: "recibos_rtn_14"
      t.check_constraint "cliente_identidad IS NULL OR length(cliente_identidad) = 13", name: "recibos_identidad_13"
      t.check_constraint "total_centavos > 0", name: "recibos_total_positivo"
      t.check_constraint "descuento_porcentaje IS NULL OR descuento_porcentaje BETWEEN 0 AND 100", name: "recibos_descuento_porcentaje"
      t.check_constraint <<~SQL.squish, name: "recibos_montos_no_negativos"
        subtotal_exento_centavos >= 0 AND subtotal_exonerado_centavos >= 0 AND subtotal_g15_centavos >= 0
        AND subtotal_g18_centavos >= 0 AND isv15_centavos >= 0 AND isv18_centavos >= 0 AND descuento_centavos >= 0
      SQL
    end

    create_table :recibo_items do |t|
      t.references :empresa, null: false, foreign_key: true
      t.references :recibo, null: false, foreign_key: true, index: { name: "idx_items_recibo" }
      t.references :producto, null: false, foreign_key: true
      t.string :descripcion, null: false
      t.string :unidad, null: false, default: "UND"
      t.string :tipo_isv, null: false
      t.integer :cantidad_milesimas, null: false
      t.integer :precio_unit_centavos, null: false
      t.integer :descuento_centavos, null: false, default: 0
      t.integer :costo_unit_centavos, null: false, default: 0
      t.integer :total_centavos, null: false
      t.timestamps

      t.check_constraint "cantidad_milesimas > 0", name: "recibo_items_cantidad_positiva"
      t.check_constraint "precio_unit_centavos >= 0 AND descuento_centavos >= 0 AND costo_unit_centavos >= 0 AND total_centavos >= 0",
                         name: "recibo_items_montos_no_negativos"
      t.check_constraint "tipo_isv IN ('g15','g18','exento','exonerado')", name: "recibo_items_tipo_isv"
    end

    execute "DROP VIEW v_cierre_sesion"
    execute vista(con_recibos: true)
  end

  def down
    execute "DROP VIEW v_cierre_sesion"
    execute vista(con_recibos: false)
    drop_table :recibo_items
    drop_table :recibos
  end

  private
    # La vista de 20261206000014; con_recibos suma lo cobrado con recibos en el turno y no cuenta el pago de una
    # factura que salió de un recibo.
    def vista(con_recibos:)
      recibos_por_forma = ->(forma) do
        return "" unless con_recibos

        " + (SELECT COALESCE(SUM(r.total_centavos), 0) FROM recibos r " \
          "WHERE r.sesion_caja_id = s.id AND r.estado <> 'anulado' AND r.forma = '#{forma}')"
      end
      sin_pago_de_recibo = con_recibos ? " AND NOT EXISTS (SELECT 1 FROM recibos rf WHERE rf.factura_id = f.id)" : ""
      columnas_recibos = con_recibos ? ", b.recibos, b.recibos_centavos" : ""
      subconsulta_recibos = if con_recibos
        <<~SQL
          ,
          (SELECT COUNT(*) FROM recibos r WHERE r.sesion_caja_id = s.id AND r.estado <> 'anulado') AS recibos,
          (SELECT COALESCE(SUM(r.total_centavos), 0) FROM recibos r
            WHERE r.sesion_caja_id = s.id AND r.estado <> 'anulado')                      AS recibos_centavos
        SQL
      else
        ""
      end

      <<~SQL
        CREATE VIEW v_cierre_sesion AS
        SELECT
          b.sesion_id, b.empresa_id, b.caja_id, b.tienda_id, b.usuario_id, b.fecha, b.abierta_at, b.cerrada_at,
          b.fondo_inicial_centavos, b.efectivo, b.tarjeta, b.transferencia, b.credito,
          b.devoluciones_efectivo, b.neto_movimientos,
          b.fondo_inicial_centavos + b.efectivo - b.devoluciones_efectivo + b.neto_movimientos
                                                                                       AS efectivo_esperado_calculado_centavos,
          b.efectivo_contado_centavos,
          b.efectivo_esperado_guardado_centavos,
          b.diferencia_centavos,
          b.primera_factura, b.ultima_factura, b.anuladas#{columnas_recibos}
        FROM (
          SELECT
            s.id AS sesion_id, s.empresa_id, s.caja_id, c.tienda_id, s.usuario_id,
            date(s.abierta_at, '-6 hours') AS fecha,
            s.abierta_at, s.cerrada_at,
            s.fondo_inicial_centavos,
            COALESCE(SUM(p.monto_centavos) FILTER (WHERE p.forma = 'efectivo'),      0)#{recibos_por_forma.("efectivo")} AS efectivo,
            COALESCE(SUM(p.monto_centavos) FILTER (WHERE p.forma = 'tarjeta'),       0)#{recibos_por_forma.("tarjeta")} AS tarjeta,
            COALESCE(SUM(p.monto_centavos) FILTER (WHERE p.forma = 'transferencia'), 0)#{recibos_por_forma.("transferencia")} AS transferencia,
            COALESCE(SUM(p.monto_centavos) FILTER (WHERE p.forma = 'credito'),       0) AS credito,
            (SELECT COALESCE(SUM(pn.monto_centavos), 0)
               FROM facturas n JOIN pagos pn ON pn.factura_id = n.id
              WHERE n.sesion_caja_id = s.id AND n.tipo_documento = '06' AND n.estado = 'emitida'
                AND pn.forma = 'efectivo')                                                AS devoluciones_efectivo,
            (SELECT COALESCE(SUM(CASE WHEN m.tipo = 'entrada' THEN m.monto_centavos ELSE -m.monto_centavos END), 0)
               FROM movimientos_caja m WHERE m.sesion_caja_id = s.id)                    AS neto_movimientos,
            s.efectivo_contado_centavos,
            s.efectivo_esperado_centavos AS efectivo_esperado_guardado_centavos,
            s.diferencia_centavos,
            (SELECT MIN(numero) FROM facturas WHERE sesion_caja_id = s.id AND tipo_documento = '01') AS primera_factura,
            (SELECT MAX(numero) FROM facturas WHERE sesion_caja_id = s.id AND tipo_documento = '01') AS ultima_factura,
            (SELECT COUNT(*) FROM facturas WHERE sesion_caja_id = s.id AND tipo_documento = '01' AND estado = 'anulada') AS anuladas#{subconsulta_recibos}
          FROM sesiones_caja s
          JOIN cajas c ON c.id = s.caja_id
          LEFT JOIN facturas f ON f.sesion_caja_id = s.id AND f.estado = 'emitida' AND f.tipo_documento = '01'
          LEFT JOIN pagos p    ON p.factura_id = f.id#{sin_pago_de_recibo}
          GROUP BY s.id
        ) b
      SQL
    end
end
