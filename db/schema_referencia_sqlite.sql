-- =====================================================================
-- POS / Inventario / Facturación SAR — esquema mínimo para SQLite 3.35+
-- Multi-tenant en un solo archivo: cada tabla de negocio lleva empresa_id.
-- Excepción: usuarios es global (un correo para todo el sistema); membresias
-- dice en qué empresas trabaja cada usuario y con qué rol.
-- DINERO EN CENTAVOS (INTEGER): L 85.50 = 8550. Nunca REAL para dinero.
-- CANTIDADES EN MILÉSIMAS (INTEGER): 1.5 lb = 1500. Nunca REAL (invoicehn rechaza Float).
-- Fechas en TEXT ISO-8601 (UTC).
-- Requisitos fiscales de cada campo: docs/SAR.md
-- Ejecutar siempre con: PRAGMA foreign_keys = ON; PRAGMA journal_mode = WAL;
-- =====================================================================

PRAGMA foreign_keys = ON;

-- ---------- Tenant y tiendas ----------
-- Datos del emisor que exige el Art. 10 num. 1 (los 7 se imprimen en la factura).
CREATE TABLE empresas (
  id                 INTEGER PRIMARY KEY,
  razon_social       TEXT NOT NULL,
  nombre_comercial   TEXT,
  rtn                TEXT UNIQUE CHECK (rtn IS NULL OR length(rtn) = 14), -- obligatorio para facturar
  direccion          TEXT,                         -- casa matriz
  telefono           TEXT,
  email              TEXT,                         -- el notificado al SAR
  activa             INTEGER NOT NULL DEFAULT 1 CHECK (activa IN (0,1)),
  created_at         TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE tiendas (
  id               INTEGER PRIMARY KEY,
  empresa_id       INTEGER NOT NULL REFERENCES empresas(id),
  nombre           TEXT NOT NULL,
  establecimiento  TEXT NOT NULL DEFAULT '000' CHECK (length(establecimiento) = 3), -- código asignado por el SAR
  direccion        TEXT,                           -- dirección del establecimiento (Art. 10 num. 1)
  telefono         TEXT,
  plan             TEXT NOT NULL DEFAULT 'basico' CHECK (plan IN ('basico','pro','total')),
  modulos          TEXT NOT NULL DEFAULT '{}' CHECK (json_valid(modulos)), -- {"inventario":true,...}
  activa           INTEGER NOT NULL DEFAULT 1 CHECK (activa IN (0,1)),
  created_at       TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX idx_tiendas_empresa ON tiendas (empresa_id);

-- ---------- Usuarios, membresías y roles ----------
-- Global: no lleva empresa_id ni acts_as_tenant.
CREATE TABLE usuarios (
  id               INTEGER PRIMARY KEY,
  nombre           TEXT NOT NULL,
  email            TEXT NOT NULL UNIQUE COLLATE NOCASE,
  password_digest  TEXT NOT NULL,
  activo           INTEGER NOT NULL DEFAULT 1 CHECK (activo IN (0,1)),
  created_at       TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Un usuario puede estar en varias empresas, con un rol en cada una.
-- La empresa activa se guarda en la sesión y se verifica contra esta tabla en cada request.
CREATE TABLE membresias (
  id          INTEGER PRIMARY KEY,
  usuario_id  INTEGER NOT NULL REFERENCES usuarios(id),
  empresa_id  INTEGER NOT NULL REFERENCES empresas(id),
  rol         TEXT NOT NULL CHECK (rol IN ('admin','supervisor','cajero','bodeguero')),
  tienda_id   INTEGER REFERENCES tiendas(id),      -- NULL = todas las tiendas de la empresa
  activa      INTEGER NOT NULL DEFAULT 1 CHECK (activa IN (0,1)),
  created_at  TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE (usuario_id, empresa_id)
);
CREATE INDEX idx_membresias_empresa ON membresias (empresa_id);

-- ---------- Cajas y bodegas ----------
CREATE TABLE cajas (
  id             INTEGER PRIMARY KEY,
  empresa_id     INTEGER NOT NULL REFERENCES empresas(id),
  tienda_id      INTEGER NOT NULL REFERENCES tiendas(id),
  nombre         TEXT NOT NULL,
  punto_emision  TEXT NOT NULL DEFAULT '001' CHECK (length(punto_emision) = 3), -- código asignado por el SAR
  activa         INTEGER NOT NULL DEFAULT 1 CHECK (activa IN (0,1))
);

CREATE TABLE bodegas (
  id          INTEGER PRIMARY KEY,
  empresa_id  INTEGER NOT NULL REFERENCES empresas(id),
  tienda_id   INTEGER NOT NULL REFERENCES tiendas(id),
  nombre      TEXT NOT NULL,
  activa      INTEGER NOT NULL DEFAULT 1 CHECK (activa IN (0,1))
);

-- ---------- Productos e inventario ----------
CREATE TABLE productos (
  id                       INTEGER PRIMARY KEY,
  empresa_id               INTEGER NOT NULL REFERENCES empresas(id),
  codigo                   TEXT NOT NULL,          -- SKU o código de barras
  nombre                   TEXT NOT NULL,
  categoria                TEXT,
  unidad                   TEXT NOT NULL DEFAULT 'UND',
  precio_centavos          INTEGER NOT NULL CHECK (precio_centavos >= 0), -- con ISV incluido
  costo_centavos           INTEGER NOT NULL DEFAULT 0,                    -- costo promedio
  tipo_isv                 TEXT NOT NULL DEFAULT 'g15' CHECK (tipo_isv IN ('g15','g18','exento')),
  stock_minimo_milesimas   INTEGER NOT NULL DEFAULT 0,
  activo                   INTEGER NOT NULL DEFAULT 1 CHECK (activo IN (0,1)),
  UNIQUE (empresa_id, codigo)
);
CREATE INDEX idx_productos_nombre ON productos (empresa_id, nombre);

-- Stock actual por bodega (se actualiza en la misma transacción que el movimiento).
-- Lleva id propio (Rails lo necesita) y empresa_id (acts_as_tenant).
CREATE TABLE existencias (
  id                   INTEGER PRIMARY KEY,
  empresa_id           INTEGER NOT NULL REFERENCES empresas(id),
  bodega_id            INTEGER NOT NULL REFERENCES bodegas(id),
  producto_id          INTEGER NOT NULL REFERENCES productos(id),
  cantidad_milesimas   INTEGER NOT NULL DEFAULT 0,
  UNIQUE (bodega_id, producto_id)
);
CREATE INDEX idx_existencias_empresa ON existencias (empresa_id);

-- Kardex
CREATE TABLE movimientos_inventario (
  id                   INTEGER PRIMARY KEY,
  empresa_id           INTEGER NOT NULL REFERENCES empresas(id),
  bodega_id            INTEGER NOT NULL REFERENCES bodegas(id),
  producto_id          INTEGER NOT NULL REFERENCES productos(id),
  tipo                 TEXT NOT NULL CHECK (tipo IN
                         ('compra','venta','ajuste','traslado_salida','traslado_entrada','devolucion')),
  cantidad_milesimas   INTEGER NOT NULL,           -- + entra, - sale
  costo_unit_centavos  INTEGER NOT NULL DEFAULT 0,
  referencia           TEXT,                       -- # factura, # compra, # traslado
  usuario_id           INTEGER REFERENCES usuarios(id),
  created_at           TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX idx_kardex ON movimientos_inventario (producto_id, created_at);

-- ---------- Clientes ----------
CREATE TABLE clientes (
  id                     INTEGER PRIMARY KEY,
  empresa_id             INTEGER NOT NULL REFERENCES empresas(id),
  tipo                   TEXT NOT NULL DEFAULT 'contribuyente'
                           CHECK (tipo IN ('contribuyente','exonerado')),
  nombre                 TEXT NOT NULL,
  rtn                    TEXT CHECK (rtn IS NULL OR length(rtn) = 14),
  constancia_exonerado   TEXT,                     -- Registro de Exonerados (Art. 10 num. 8)
  registro_sag           TEXT,                     -- registro de la SAG (Art. 10 num. 8)
  telefono               TEXT,
  email                  TEXT
);

-- ---------- Facturación SAR ----------
-- Autorizaciones del SAR. Una por caja (punto de emisión) y tipo de documento (Art. 59).
-- Un rango nuevo puede continuar la numeración del anterior; no se borra el viejo.
CREATE TABLE cai_rangos (
  id              INTEGER PRIMARY KEY,
  empresa_id      INTEGER NOT NULL REFERENCES empresas(id),
  caja_id         INTEGER NOT NULL REFERENCES cajas(id),
  cai             TEXT NOT NULL,                   -- se guarda e imprime tal cual
  tipo_documento  TEXT NOT NULL DEFAULT '01' CHECK (tipo_documento IN ('01','06','07')), -- factura, NC, ND (Acuerdo 609-2017)
  rango_inicial   INTEGER NOT NULL,
  rango_final     INTEGER NOT NULL,
  fecha_limite    TEXT NOT NULL,                   -- 'YYYY-MM-DD', máximo 1 año
  activo          INTEGER NOT NULL DEFAULT 1 CHECK (activo IN (0,1)),
  CHECK (rango_final >= rango_inicial)
);
CREATE INDEX idx_cai_caja ON cai_rangos (caja_id, tipo_documento);

-- Contador por caja y tipo de documento (el "identificador" NNN-NNN-TT de invoicehn).
-- Se lee y avanza dentro de la misma transacción que guarda la factura.
CREATE TABLE series_documento (
  id              INTEGER PRIMARY KEY,
  empresa_id      INTEGER NOT NULL REFERENCES empresas(id),
  caja_id         INTEGER NOT NULL REFERENCES cajas(id),
  tipo_documento  TEXT NOT NULL CHECK (tipo_documento IN ('01','06','07')),
  ultimo_numero   INTEGER NOT NULL DEFAULT 0,      -- último correlativo consumido
  UNIQUE (caja_id, tipo_documento)
);

CREATE TABLE sesiones_caja (
  id                          INTEGER PRIMARY KEY,
  empresa_id                  INTEGER NOT NULL REFERENCES empresas(id),
  caja_id                     INTEGER NOT NULL REFERENCES cajas(id),
  usuario_id                  INTEGER NOT NULL REFERENCES usuarios(id),
  abierta_at                  TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  fondo_inicial_centavos      INTEGER NOT NULL DEFAULT 0,
  cerrada_at                  TEXT,
  efectivo_contado_centavos   INTEGER,
  efectivo_esperado_centavos  INTEGER,
  diferencia_centavos         INTEGER,             -- + sobrante / - faltante
  supervisor_id               INTEGER REFERENCES usuarios(id),
  notas                       TEXT
);
-- Solo una sesión abierta por caja
CREATE UNIQUE INDEX una_sesion_abierta ON sesiones_caja (caja_id) WHERE cerrada_at IS NULL;

CREATE TABLE facturas (
  id                          INTEGER PRIMARY KEY,
  empresa_id                  INTEGER NOT NULL REFERENCES empresas(id),
  tienda_id                   INTEGER NOT NULL REFERENCES tiendas(id),
  sesion_caja_id              INTEGER NOT NULL REFERENCES sesiones_caja(id),
  cai_rango_id                INTEGER NOT NULL REFERENCES cai_rangos(id),
  tipo_documento              TEXT NOT NULL DEFAULT '01' CHECK (tipo_documento IN ('01','06','07')),
  numero                      TEXT NOT NULL CHECK (length(numero) = 19), -- 000-001-01-00000001
  -- Adquirente (Art. 11 num. 1-2 y Art. 10 num. 8)
  cliente_id                  INTEGER REFERENCES clientes(id),
  cliente_nombre              TEXT NOT NULL DEFAULT 'CONSUMIDOR FINAL',
  cliente_rtn                 TEXT,
  cliente_identidad           TEXT,                -- consumidor final en ventas de más de L 10,000
  orden_compra_exenta         TEXT,                -- solo exonerados
  constancia_exonerado        TEXT,
  registro_sag                TEXT,
  -- Desglose por tratamiento y tarifa (Art. 11 num. 1 g-i, l)
  subtotal_exento_centavos    INTEGER NOT NULL DEFAULT 0,
  subtotal_exonerado_centavos INTEGER NOT NULL DEFAULT 0,
  subtotal_g15_centavos       INTEGER NOT NULL DEFAULT 0,
  subtotal_g18_centavos       INTEGER NOT NULL DEFAULT 0,
  isv15_centavos              INTEGER NOT NULL DEFAULT 0,
  isv18_centavos              INTEGER NOT NULL DEFAULT 0,
  descuento_centavos          INTEGER NOT NULL DEFAULT 0, -- el impreso en el resumen: sin ISV (invoicehn Invoice#discount)
  total_centavos              INTEGER NOT NULL,
  -- Notas de crédito y débito: documento al que se aplican (Arts. 26 y 28)
  factura_referencia_id       INTEGER REFERENCES facturas(id),
  motivo                      TEXT,
  -- Anulación (Art. 41): se conserva el número
  estado                      TEXT NOT NULL DEFAULT 'emitida' CHECK (estado IN ('emitida','anulada')),
  anulada_at                  TEXT,
  motivo_anulacion            TEXT,
  usuario_id                  INTEGER NOT NULL REFERENCES usuarios(id),
  created_at                  TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE (empresa_id, numero),
  CHECK (estado = 'emitida' OR (anulada_at IS NOT NULL AND motivo_anulacion IS NOT NULL))
);
CREATE INDEX idx_facturas_tienda_fecha ON facturas (tienda_id, created_at);
CREATE INDEX idx_facturas_sesion ON facturas (sesion_caja_id);

CREATE TABLE factura_items (
  id                    INTEGER PRIMARY KEY,
  empresa_id            INTEGER NOT NULL REFERENCES empresas(id),
  factura_id            INTEGER NOT NULL REFERENCES facturas(id) ON DELETE CASCADE,
  producto_id           INTEGER NOT NULL REFERENCES productos(id),
  descripcion           TEXT NOT NULL,
  cantidad_milesimas    INTEGER NOT NULL,
  precio_unit_centavos  INTEGER NOT NULL,          -- con ISV incluido
  descuento_centavos    INTEGER NOT NULL DEFAULT 0,   -- con ISV incluido, como en el detalle
  costo_unit_centavos   INTEGER NOT NULL DEFAULT 0,
  tipo_isv              TEXT NOT NULL CHECK (tipo_isv IN ('g15','g18','exento','exonerado')),
  total_centavos        INTEGER NOT NULL           -- con ISV, después del descuento
);
CREATE INDEX idx_items_factura ON factura_items (factura_id);

CREATE TABLE pagos (
  id              INTEGER PRIMARY KEY,
  empresa_id      INTEGER NOT NULL REFERENCES empresas(id),
  factura_id      INTEGER NOT NULL REFERENCES facturas(id) ON DELETE CASCADE,
  forma           TEXT NOT NULL CHECK (forma IN ('efectivo','tarjeta','transferencia','credito')),
  monto_centavos  INTEGER NOT NULL,
  referencia      TEXT
);
CREATE INDEX idx_pagos_factura ON pagos (factura_id);

CREATE TABLE movimientos_caja (
  id              INTEGER PRIMARY KEY,
  empresa_id      INTEGER NOT NULL REFERENCES empresas(id),
  sesion_caja_id  INTEGER NOT NULL REFERENCES sesiones_caja(id),
  tipo            TEXT NOT NULL CHECK (tipo IN ('entrada','salida')),
  monto_centavos  INTEGER NOT NULL CHECK (monto_centavos > 0),
  motivo          TEXT NOT NULL,
  usuario_id      INTEGER NOT NULL REFERENCES usuarios(id),
  created_at      TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- =====================================================================
-- REPORTES (SQLite: date()/strftime() en lugar de date_trunc)
-- Ojo: CURRENT_TIMESTAMP es UTC. Honduras = UTC-6 → usar date(x, '-6 hours').
-- Solo facturas (tipo 01); las notas de crédito y débito se reportan aparte.
-- =====================================================================

CREATE VIEW v_cierre_sesion AS
SELECT
  s.id AS sesion_id, s.empresa_id, s.caja_id, c.tienda_id, s.usuario_id,
  date(s.abierta_at, '-6 hours') AS fecha,
  s.fondo_inicial_centavos,
  COALESCE(SUM(p.monto_centavos) FILTER (WHERE p.forma = 'efectivo'),      0) AS efectivo,
  COALESCE(SUM(p.monto_centavos) FILTER (WHERE p.forma = 'tarjeta'),       0) AS tarjeta,
  COALESCE(SUM(p.monto_centavos) FILTER (WHERE p.forma = 'transferencia'), 0) AS transferencia,
  COALESCE(SUM(p.monto_centavos) FILTER (WHERE p.forma = 'credito'),       0) AS credito,
  (SELECT COALESCE(SUM(CASE WHEN m.tipo = 'entrada' THEN m.monto_centavos ELSE -m.monto_centavos END), 0)
     FROM movimientos_caja m WHERE m.sesion_caja_id = s.id)                    AS neto_movimientos,
  s.efectivo_contado_centavos, s.diferencia_centavos,
  (SELECT MIN(numero) FROM facturas WHERE sesion_caja_id = s.id AND tipo_documento = '01') AS primera_factura,
  (SELECT MAX(numero) FROM facturas WHERE sesion_caja_id = s.id AND tipo_documento = '01') AS ultima_factura,
  (SELECT COUNT(*) FROM facturas WHERE sesion_caja_id = s.id AND tipo_documento = '01' AND estado = 'anulada') AS anuladas
FROM sesiones_caja s
JOIN cajas c ON c.id = s.caja_id
LEFT JOIN facturas f ON f.sesion_caja_id = s.id AND f.estado = 'emitida' AND f.tipo_documento = '01'
LEFT JOIN pagos p    ON p.factura_id = f.id
GROUP BY s.id;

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
GROUP BY empresa_id, tienda_id, date(created_at, '-6 hours');

-- Ejemplos:
-- Semanal: SELECT tienda_id, strftime('%Y-W%W', fecha) AS semana, SUM(total)/100.0 FROM v_ventas_diarias GROUP BY 1,2;
-- Mensual: SELECT tienda_id, strftime('%Y-%m', fecha) AS mes, SUM(total)/100.0, SUM(isv15+isv18)/100.0 FROM v_ventas_diarias GROUP BY 1,2;
-- Faltantes por cajero en el mes:
--   SELECT usuario_id, SUM(diferencia_centavos)/100.0 FROM sesiones_caja
--   WHERE cerrada_at >= strftime('%Y-%m-01', 'now') GROUP BY usuario_id;
-- Productos bajo mínimo:
--   SELECT p.codigo, p.nombre, e.cantidad_milesimas / 1000.0, p.stock_minimo_milesimas / 1000.0
--   FROM existencias e JOIN productos p ON p.id = e.producto_id
--   WHERE e.cantidad_milesimas <= p.stock_minimo_milesimas;
