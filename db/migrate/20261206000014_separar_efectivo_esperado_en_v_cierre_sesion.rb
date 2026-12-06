# v_cierre_sesion exponía sesiones_caja.efectivo_esperado_centavos (lo guardado al cerrar) con el mismo nombre
# que CierreSesion#efectivo_esperado_centavos (lo calculado en Ruby): pick/sum en SQL y el lector en Ruby no
# coincidían. Ahora la vista trae las dos cifras con nombres distintos y las dos salen de SQL:
#   efectivo_esperado_calculado_centavos = fondo + efectivo − devoluciones_efectivo + neto_movimientos (en vivo)
#   efectivo_esperado_guardado_centavos  = sesiones_caja.efectivo_esperado_centavos (lo que se guardó al cerrar)
class SepararEfectivoEsperadoEnVCierreSesion < ActiveRecord::Migration[8.1]
  # Igual a la vista de 20261206000013, con la cifra calculada aparte (SQLite no deja usar un alias del
  # SELECT en el mismo SELECT: se calcula sobre la subconsulta).
  def up
    execute "DROP VIEW v_cierre_sesion"
    execute <<~SQL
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
        b.primera_factura, b.ultima_factura, b.anuladas
      FROM (
        SELECT
          s.id AS sesion_id, s.empresa_id, s.caja_id, c.tienda_id, s.usuario_id,
          date(s.abierta_at, '-6 hours') AS fecha,
          s.abierta_at, s.cerrada_at,
          s.fondo_inicial_centavos,
          COALESCE(SUM(p.monto_centavos) FILTER (WHERE p.forma = 'efectivo'),      0) AS efectivo,
          COALESCE(SUM(p.monto_centavos) FILTER (WHERE p.forma = 'tarjeta'),       0) AS tarjeta,
          COALESCE(SUM(p.monto_centavos) FILTER (WHERE p.forma = 'transferencia'), 0) AS transferencia,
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
          (SELECT COUNT(*) FROM facturas WHERE sesion_caja_id = s.id AND tipo_documento = '01' AND estado = 'anulada') AS anuladas
        FROM sesiones_caja s
        JOIN cajas c ON c.id = s.caja_id
        LEFT JOIN facturas f ON f.sesion_caja_id = s.id AND f.estado = 'emitida' AND f.tipo_documento = '01'
        LEFT JOIN pagos p    ON p.factura_id = f.id
        GROUP BY s.id
      ) b
    SQL
  end

  def down
    execute "DROP VIEW v_cierre_sesion"
    execute <<~SQL
      CREATE VIEW v_cierre_sesion AS
      SELECT
        s.id AS sesion_id, s.empresa_id, s.caja_id, c.tienda_id, s.usuario_id,
        date(s.abierta_at, '-6 hours') AS fecha,
        s.abierta_at, s.cerrada_at,
        s.fondo_inicial_centavos,
        COALESCE(SUM(p.monto_centavos) FILTER (WHERE p.forma = 'efectivo'),      0) AS efectivo,
        COALESCE(SUM(p.monto_centavos) FILTER (WHERE p.forma = 'tarjeta'),       0) AS tarjeta,
        COALESCE(SUM(p.monto_centavos) FILTER (WHERE p.forma = 'transferencia'), 0) AS transferencia,
        COALESCE(SUM(p.monto_centavos) FILTER (WHERE p.forma = 'credito'),       0) AS credito,
        (SELECT COALESCE(SUM(pn.monto_centavos), 0)
           FROM facturas n JOIN pagos pn ON pn.factura_id = n.id
          WHERE n.sesion_caja_id = s.id AND n.tipo_documento = '06' AND n.estado = 'emitida'
            AND pn.forma = 'efectivo')                                                AS devoluciones_efectivo,
        (SELECT COALESCE(SUM(CASE WHEN m.tipo = 'entrada' THEN m.monto_centavos ELSE -m.monto_centavos END), 0)
           FROM movimientos_caja m WHERE m.sesion_caja_id = s.id)                    AS neto_movimientos,
        s.efectivo_contado_centavos, s.efectivo_esperado_centavos, s.diferencia_centavos,
        (SELECT MIN(numero) FROM facturas WHERE sesion_caja_id = s.id AND tipo_documento = '01') AS primera_factura,
        (SELECT MAX(numero) FROM facturas WHERE sesion_caja_id = s.id AND tipo_documento = '01') AS ultima_factura,
        (SELECT COUNT(*) FROM facturas WHERE sesion_caja_id = s.id AND tipo_documento = '01' AND estado = 'anulada') AS anuladas
      FROM sesiones_caja s
      JOIN cajas c ON c.id = s.caja_id
      LEFT JOIN facturas f ON f.sesion_caja_id = s.id AND f.estado = 'emitida' AND f.tipo_documento = '01'
      LEFT JOIN pagos p    ON p.factura_id = f.id
      GROUP BY s.id
    SQL
  end
end
