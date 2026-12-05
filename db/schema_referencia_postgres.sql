-- =====================================================================
-- POS / Inventario / Facturación SAR — esquema mínimo (PostgreSQL 15+)
-- Multi-tenant: cada tabla de negocio lleva empresa_id.
-- Montos en lempiras: numeric(12,2). Cantidades: numeric(12,3).
-- =====================================================================

-- ---------- Tenant y tiendas ----------
CREATE TABLE empresas (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  nombre      text NOT NULL,
  rtn         char(14) UNIQUE,                -- RTN de 14 dígitos
  direccion   text,
  telefono    text,
  activa      boolean NOT NULL DEFAULT true,
  created_at  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE tiendas (
  id            bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  empresa_id    bigint NOT NULL REFERENCES empresas,
  nombre        text NOT NULL,
  establecimiento char(3) NOT NULL DEFAULT '000', -- parte 1 del número de factura
  plan          text NOT NULL DEFAULT 'basico' CHECK (plan IN ('basico','pro','total')),
  modulos       jsonb NOT NULL DEFAULT '{}',    -- {"inventario":true,"reportes":true,...}
  activa        boolean NOT NULL DEFAULT true,
  created_at    timestamptz NOT NULL DEFAULT now()
);

-- ---------- Usuarios y roles ----------
CREATE TABLE usuarios (
  id               bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  empresa_id       bigint NOT NULL REFERENCES empresas,
  tienda_id        bigint REFERENCES tiendas,        -- NULL = todas las tiendas
  nombre           text NOT NULL,
  email            text NOT NULL,
  password_digest  text NOT NULL,
  rol              text NOT NULL CHECK (rol IN ('admin','supervisor','cajero','bodeguero')),
  activo           boolean NOT NULL DEFAULT true,
  created_at       timestamptz NOT NULL DEFAULT now(),
  UNIQUE (empresa_id, email)
);

-- ---------- Cajas y bodegas ----------
CREATE TABLE cajas (
  id              bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  empresa_id      bigint NOT NULL REFERENCES empresas,
  tienda_id       bigint NOT NULL REFERENCES tiendas,
  nombre          text NOT NULL,
  punto_emision   char(3) NOT NULL DEFAULT '001',   -- parte 2 del número de factura
  activa          boolean NOT NULL DEFAULT true
);

CREATE TABLE bodegas (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  empresa_id  bigint NOT NULL REFERENCES empresas,
  tienda_id   bigint NOT NULL REFERENCES tiendas,
  nombre      text NOT NULL,
  activa      boolean NOT NULL DEFAULT true
);

-- ---------- Productos e inventario ----------
CREATE TABLE productos (
  id            bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  empresa_id    bigint NOT NULL REFERENCES empresas,
  codigo        text NOT NULL,                 -- SKU o código de barras
  nombre        text NOT NULL,
  categoria     text,
  unidad        text NOT NULL DEFAULT 'UND',
  precio        numeric(12,2) NOT NULL,        -- precio de venta con ISV incluido
  costo         numeric(12,2) NOT NULL DEFAULT 0, -- costo promedio
  tipo_isv      text NOT NULL DEFAULT 'g15' CHECK (tipo_isv IN ('g15','g18','exento')),
  stock_minimo  numeric(12,3) NOT NULL DEFAULT 0,
  activo        boolean NOT NULL DEFAULT true,
  UNIQUE (empresa_id, codigo)
);

-- Stock actual por bodega (se actualiza junto con cada movimiento)
CREATE TABLE existencias (
  bodega_id    bigint NOT NULL REFERENCES bodegas,
  producto_id  bigint NOT NULL REFERENCES productos,
  cantidad     numeric(12,3) NOT NULL DEFAULT 0,
  PRIMARY KEY (bodega_id, producto_id)
);

-- Kardex: toda entrada/salida queda registrada
CREATE TABLE movimientos_inventario (
  id           bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  empresa_id   bigint NOT NULL REFERENCES empresas,
  bodega_id    bigint NOT NULL REFERENCES bodegas,
  producto_id  bigint NOT NULL REFERENCES productos,
  tipo         text NOT NULL CHECK (tipo IN
                 ('compra','venta','ajuste','traslado_salida','traslado_entrada','devolucion')),
  cantidad     numeric(12,3) NOT NULL,         -- + entra, - sale
  costo_unit   numeric(12,2) NOT NULL DEFAULT 0,
  referencia   text,                           -- # factura, # compra, # traslado
  usuario_id   bigint REFERENCES usuarios,
  created_at   timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX ON movimientos_inventario (producto_id, created_at);

-- ---------- Clientes ----------
CREATE TABLE clientes (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  empresa_id  bigint NOT NULL REFERENCES empresas,
  nombre      text NOT NULL,
  rtn         char(14),                        -- opcional (consumidor final sin RTN)
  telefono    text,
  email       text
);

-- ---------- Facturación SAR ----------
-- Rango autorizado (CAI) por caja / punto de emisión
CREATE TABLE cai_rangos (
  id                bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  empresa_id        bigint NOT NULL REFERENCES empresas,
  caja_id           bigint NOT NULL REFERENCES cajas,
  cai               text NOT NULL,             -- XXXXXX-XXXXXX-XXXXXX-XXXXXX-XXXXXX-XX
  tipo_documento    char(2) NOT NULL DEFAULT '01', -- 01 factura, 03 nota de crédito, etc.
  rango_inicial     integer NOT NULL,
  rango_final       integer NOT NULL,
  siguiente         integer NOT NULL,          -- próximo correlativo a usar
  fecha_limite      date NOT NULL,             -- fecha límite de emisión
  activo            boolean NOT NULL DEFAULT true,
  CHECK (siguiente BETWEEN rango_inicial AND rango_final + 1)
);

CREATE TABLE sesiones_caja (                   -- apertura → cierre (turno)
  id                bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  empresa_id        bigint NOT NULL REFERENCES empresas,
  caja_id           bigint NOT NULL REFERENCES cajas,
  usuario_id        bigint NOT NULL REFERENCES usuarios,
  abierta_at        timestamptz NOT NULL DEFAULT now(),
  fondo_inicial     numeric(12,2) NOT NULL DEFAULT 0,
  cerrada_at        timestamptz,
  efectivo_contado  numeric(12,2),             -- lo que el cajero contó al cierre
  efectivo_esperado numeric(12,2),             -- calculado al cerrar
  diferencia        numeric(12,2),             -- contado - esperado (+ sobrante / - faltante)
  supervisor_id     bigint REFERENCES usuarios,
  notas             text
);
-- Solo una sesión abierta por caja
CREATE UNIQUE INDEX una_sesion_abierta ON sesiones_caja (caja_id) WHERE cerrada_at IS NULL;

CREATE TABLE facturas (
  id               bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  empresa_id       bigint NOT NULL REFERENCES empresas,
  tienda_id        bigint NOT NULL REFERENCES tiendas,
  sesion_caja_id   bigint NOT NULL REFERENCES sesiones_caja,
  cai_rango_id     bigint NOT NULL REFERENCES cai_rangos,
  numero           char(19) NOT NULL,          -- 000-001-01-00000001
  cliente_id       bigint REFERENCES clientes,
  cliente_nombre   text NOT NULL DEFAULT 'Consumidor Final',
  cliente_rtn      char(14),
  subtotal_exento  numeric(12,2) NOT NULL DEFAULT 0,
  subtotal_g15     numeric(12,2) NOT NULL DEFAULT 0,
  subtotal_g18     numeric(12,2) NOT NULL DEFAULT 0,
  isv15            numeric(12,2) NOT NULL DEFAULT 0,
  isv18            numeric(12,2) NOT NULL DEFAULT 0,
  descuento        numeric(12,2) NOT NULL DEFAULT 0,
  total            numeric(12,2) NOT NULL,
  estado           text NOT NULL DEFAULT 'emitida' CHECK (estado IN ('emitida','anulada')),
  usuario_id       bigint NOT NULL REFERENCES usuarios,
  created_at       timestamptz NOT NULL DEFAULT now(),
  UNIQUE (empresa_id, numero)
);
CREATE INDEX ON facturas (tienda_id, created_at);

CREATE TABLE factura_items (
  id           bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  factura_id   bigint NOT NULL REFERENCES facturas ON DELETE CASCADE,
  producto_id  bigint NOT NULL REFERENCES productos,
  descripcion  text NOT NULL,                  -- copia del nombre al momento de vender
  cantidad     numeric(12,3) NOT NULL,
  precio_unit  numeric(12,2) NOT NULL,
  costo_unit   numeric(12,2) NOT NULL DEFAULT 0, -- para reporte de utilidad
  tipo_isv     text NOT NULL,
  total        numeric(12,2) NOT NULL
);

-- Una factura puede pagarse con varias formas (efectivo + tarjeta)
CREATE TABLE pagos (
  id           bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  factura_id   bigint NOT NULL REFERENCES facturas ON DELETE CASCADE,
  forma        text NOT NULL CHECK (forma IN ('efectivo','tarjeta','transferencia','credito')),
  monto        numeric(12,2) NOT NULL,
  referencia   text                            -- # autorización POS o transferencia
);

-- Entradas/salidas de efectivo que no son ventas (gastos, retiros, abonos)
CREATE TABLE movimientos_caja (
  id              bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  sesion_caja_id  bigint NOT NULL REFERENCES sesiones_caja,
  tipo            text NOT NULL CHECK (tipo IN ('entrada','salida')),
  monto           numeric(12,2) NOT NULL CHECK (monto > 0),
  motivo          text NOT NULL,
  usuario_id      bigint NOT NULL REFERENCES usuarios,
  created_at      timestamptz NOT NULL DEFAULT now()
);

-- =====================================================================
-- REPORTES
-- =====================================================================

-- Cierre por sesión de caja (base del cierre diario)
CREATE VIEW v_cierre_sesion AS
SELECT
  s.id AS sesion_id, s.caja_id, c.tienda_id, s.usuario_id,
  s.abierta_at::date AS fecha, s.fondo_inicial,
  COALESCE(SUM(p.monto) FILTER (WHERE p.forma = 'efectivo'),      0) AS ventas_efectivo,
  COALESCE(SUM(p.monto) FILTER (WHERE p.forma = 'tarjeta'),       0) AS ventas_tarjeta,
  COALESCE(SUM(p.monto) FILTER (WHERE p.forma = 'transferencia'), 0) AS ventas_transferencia,
  COALESCE(SUM(p.monto) FILTER (WHERE p.forma = 'credito'),       0) AS ventas_credito,
  (SELECT COALESCE(SUM(CASE WHEN m.tipo='entrada' THEN m.monto ELSE -m.monto END),0)
     FROM movimientos_caja m WHERE m.sesion_caja_id = s.id)          AS neto_movimientos,
  s.efectivo_contado, s.diferencia,
  MIN(f.numero) AS primera_factura, MAX(f.numero) AS ultima_factura,
  COUNT(DISTINCT f.id) FILTER (WHERE f.estado = 'anulada')           AS anuladas
FROM sesiones_caja s
JOIN cajas c ON c.id = s.caja_id
LEFT JOIN facturas f ON f.sesion_caja_id = s.id
LEFT JOIN pagos p    ON p.factura_id = f.id AND f.estado = 'emitida'
GROUP BY s.id, c.tienda_id;

-- Ventas diarias por tienda (agrupar por semana/mes con date_trunc)
CREATE VIEW v_ventas_diarias AS
SELECT
  f.empresa_id, f.tienda_id, f.created_at::date AS fecha,
  COUNT(*)                                 AS num_facturas,
  SUM(f.subtotal_exento)                   AS exento,
  SUM(f.subtotal_g15)                      AS gravado15,
  SUM(f.subtotal_g18)                      AS gravado18,
  SUM(f.isv15)                             AS isv15,
  SUM(f.isv18)                             AS isv18,
  SUM(f.total)                             AS total
FROM facturas f
WHERE f.estado = 'emitida'
GROUP BY f.empresa_id, f.tienda_id, f.created_at::date;

-- Ejemplos:
-- Semanal:  SELECT tienda_id, date_trunc('week',  fecha) AS semana, SUM(total) FROM v_ventas_diarias GROUP BY 1,2;
-- Mensual:  SELECT tienda_id, date_trunc('month', fecha) AS mes,    SUM(total), SUM(isv15+isv18) FROM v_ventas_diarias GROUP BY 1,2;
-- Faltantes por cajero en el mes:
--   SELECT usuario_id, SUM(diferencia) FROM sesiones_caja
--   WHERE cerrada_at >= date_trunc('month', now()) GROUP BY usuario_id;
-- Productos bajo mínimo:
--   SELECT p.codigo, p.nombre, e.cantidad, p.stock_minimo
--   FROM existencias e JOIN productos p ON p.id = e.producto_id
--   WHERE e.cantidad <= p.stock_minimo;
