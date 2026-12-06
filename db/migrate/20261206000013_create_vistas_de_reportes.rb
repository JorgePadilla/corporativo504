# Vistas de reportes. SQLite: date(x, '-6 hours') = fecha en Honduras (UTC-6 todo el año).
# Las sumas por forma de pago cuentan solo facturas (01) emitidas; las notas de crédito (06)
# se reportan aparte (devoluciones_efectivo y v_notas_credito_diarias).
class CreateVistasDeReportes < ActiveRecord::Migration[8.1]
  def up
    # Cada agregado de otra tabla va en una subconsulta correlacionada: un segundo LEFT JOIN
    # multiplicaría las sumas de pagos.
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

    execute <<~SQL
      CREATE VIEW v_ventas_diarias AS
      SELECT
        empresa_id, tienda_id,
        date(created_at, '-6 hours')      AS fecha,
        COUNT(*)                          AS num_facturas,
        SUM(subtotal_exento_centavos)     AS exento,
        SUM(subtotal_exonerado_centavos)  AS exonerado,
        SUM(subtotal_g15_centavos)        AS gravado15,
        SUM(subtotal_g18_centavos)        AS gravado18,
        SUM(isv15_centavos)               AS isv15,
        SUM(isv18_centavos)               AS isv18,
        SUM(descuento_centavos)           AS descuentos,
        SUM(total_centavos)               AS total
      FROM facturas
      WHERE estado = 'emitida' AND tipo_documento = '01'
      GROUP BY empresa_id, tienda_id, date(created_at, '-6 hours')
    SQL

    execute <<~SQL
      CREATE VIEW v_notas_credito_diarias AS
      SELECT
        empresa_id, tienda_id,
        date(created_at, '-6 hours')      AS fecha,
        COUNT(*)                          AS num_notas,
        SUM(subtotal_exento_centavos)     AS exento,
        SUM(subtotal_exonerado_centavos)  AS exonerado,
        SUM(subtotal_g15_centavos)        AS gravado15,
        SUM(subtotal_g18_centavos)        AS gravado18,
        SUM(isv15_centavos)               AS isv15,
        SUM(isv18_centavos)               AS isv18,
        SUM(descuento_centavos)           AS descuentos,
        SUM(total_centavos)               AS total
      FROM facturas
      WHERE estado = 'emitida' AND tipo_documento = '06'
      GROUP BY empresa_id, tienda_id, date(created_at, '-6 hours')
    SQL
  end

  def down
    execute "DROP VIEW v_notas_credito_diarias"
    execute "DROP VIEW v_ventas_diarias"
    execute "DROP VIEW v_cierre_sesion"
  end
end
