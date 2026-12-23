CREATE TABLE "schema_migrations" ("version" varchar NOT NULL PRIMARY KEY);
CREATE TABLE "ar_internal_metadata" ("key" varchar NOT NULL PRIMARY KEY, "value" varchar, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL);
CREATE TABLE "tiendas" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "nombre" varchar NOT NULL, "establecimiento" varchar DEFAULT '000' NOT NULL, "direccion" varchar, "telefono" varchar, "plan" varchar DEFAULT 'basico' NOT NULL, "modulos" json DEFAULT '{}' NOT NULL, "activa" boolean DEFAULT TRUE NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_f215fc2a48"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT tiendas_establecimiento_3 CHECK (length(establecimiento) = 3), CONSTRAINT tiendas_plan CHECK (plan IN ('basico','pro','total')), CONSTRAINT tiendas_modulos_json CHECK (json_valid(modulos)), CONSTRAINT tiendas_activa_bool CHECK (activa IN (0,1)));
CREATE INDEX "index_tiendas_on_empresa_id" ON "tiendas" ("empresa_id");
CREATE UNIQUE INDEX "index_tiendas_on_empresa_id_and_establecimiento" ON "tiendas" ("empresa_id", "establecimiento");
CREATE TABLE "sesiones_usuario" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "usuario_id" integer NOT NULL, "empresa_id" integer, "ip_address" varchar, "user_agent" varchar, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_fbee90ea46"
FOREIGN KEY ("usuario_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT "fk_rails_62c8bc8e67"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
);
CREATE INDEX "index_sesiones_usuario_on_usuario_id" ON "sesiones_usuario" ("usuario_id");
CREATE INDEX "index_sesiones_usuario_on_empresa_id" ON "sesiones_usuario" ("empresa_id");
CREATE TABLE "bodegas" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "tienda_id" integer NOT NULL, "nombre" varchar NOT NULL, "activa" boolean DEFAULT TRUE NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_23104ae652"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_4fd2be5426"
FOREIGN KEY ("tienda_id")
  REFERENCES "tiendas" ("id")
, CONSTRAINT bodegas_activa_bool CHECK (activa IN (0,1)));
CREATE INDEX "index_bodegas_on_empresa_id" ON "bodegas" ("empresa_id");
CREATE INDEX "index_bodegas_on_tienda_id" ON "bodegas" ("tienda_id");
CREATE TABLE "cajas" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "tienda_id" integer NOT NULL, "bodega_id" integer NOT NULL, "nombre" varchar NOT NULL, "punto_emision" varchar DEFAULT '001' NOT NULL, "activa" boolean DEFAULT TRUE NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_fa517368fc"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_3315bde7e5"
FOREIGN KEY ("tienda_id")
  REFERENCES "tiendas" ("id")
, CONSTRAINT "fk_rails_3fb1bae708"
FOREIGN KEY ("bodega_id")
  REFERENCES "bodegas" ("id")
, CONSTRAINT cajas_punto_emision_3 CHECK (length(punto_emision) = 3), CONSTRAINT cajas_activa_bool CHECK (activa IN (0,1)));
CREATE INDEX "index_cajas_on_empresa_id" ON "cajas" ("empresa_id");
CREATE INDEX "index_cajas_on_bodega_id" ON "cajas" ("bodega_id");
CREATE UNIQUE INDEX "index_cajas_on_tienda_id_and_punto_emision" ON "cajas" ("tienda_id", "punto_emision");
CREATE TABLE "existencias" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "bodega_id" integer NOT NULL, "producto_id" integer NOT NULL, "cantidad_milesimas" integer DEFAULT 0 NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_a65db11c23"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_67dfec35be"
FOREIGN KEY ("bodega_id")
  REFERENCES "bodegas" ("id")
, CONSTRAINT "fk_rails_d7c5c12c9a"
FOREIGN KEY ("producto_id")
  REFERENCES "productos" ("id")
);
CREATE INDEX "index_existencias_on_empresa_id" ON "existencias" ("empresa_id");
CREATE INDEX "index_existencias_on_producto_id" ON "existencias" ("producto_id");
CREATE UNIQUE INDEX "index_existencias_on_bodega_id_and_producto_id" ON "existencias" ("bodega_id", "producto_id");
CREATE TABLE "clientes" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "tipo" varchar DEFAULT 'contribuyente' NOT NULL, "nombre" varchar NOT NULL, "rtn" varchar, "constancia_exonerado" varchar, "registro_sag" varchar, "telefono" varchar, "email" varchar, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_6b2ec353e1"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT clientes_tipo CHECK (tipo IN ('contribuyente','exonerado')), CONSTRAINT clientes_rtn_14 CHECK (rtn IS NULL OR length(rtn) = 14));
CREATE INDEX "index_clientes_on_empresa_id" ON "clientes" ("empresa_id");
CREATE UNIQUE INDEX "index_clientes_on_empresa_id_and_rtn" ON "clientes" ("empresa_id", "rtn") WHERE rtn IS NOT NULL;
CREATE TABLE "cai_rangos" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "caja_id" integer NOT NULL, "cai" varchar NOT NULL, "tipo_documento" varchar DEFAULT '01' NOT NULL, "rango_inicial" integer NOT NULL, "rango_final" integer NOT NULL, "fecha_limite" date NOT NULL, "activo" boolean DEFAULT TRUE NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_e6dd34eacf"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_aa4206ee96"
FOREIGN KEY ("caja_id")
  REFERENCES "cajas" ("id")
, CONSTRAINT cai_rangos_tipo_documento CHECK (tipo_documento IN ('01','06','07')), CONSTRAINT cai_rangos_rango CHECK (rango_inicial >= 1 AND rango_final >= rango_inicial), CONSTRAINT cai_rangos_activo_bool CHECK (activo IN (0,1)));
CREATE INDEX "index_cai_rangos_on_empresa_id" ON "cai_rangos" ("empresa_id");
CREATE INDEX "idx_cai_caja" ON "cai_rangos" ("caja_id", "tipo_documento");
CREATE TABLE "series_documento" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "caja_id" integer NOT NULL, "tipo_documento" varchar NOT NULL, "ultimo_numero" integer DEFAULT 0 NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_966b7577a3"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_d23f2f349a"
FOREIGN KEY ("caja_id")
  REFERENCES "cajas" ("id")
, CONSTRAINT series_documento_tipo_documento CHECK (tipo_documento IN ('01','06','07')), CONSTRAINT series_documento_ultimo_numero CHECK (ultimo_numero >= 0));
CREATE INDEX "index_series_documento_on_empresa_id" ON "series_documento" ("empresa_id");
CREATE UNIQUE INDEX "index_series_documento_on_caja_id_and_tipo_documento" ON "series_documento" ("caja_id", "tipo_documento");
CREATE TABLE "sesiones_caja" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "caja_id" integer NOT NULL, "usuario_id" integer NOT NULL, "abierta_at" datetime(6) DEFAULT CURRENT_TIMESTAMP NOT NULL, "fondo_inicial_centavos" integer DEFAULT 0 NOT NULL, "cerrada_at" datetime(6), "efectivo_contado_centavos" integer, "efectivo_esperado_centavos" integer, "diferencia_centavos" integer, "supervisor_id" integer, "notas" text, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_b1147e2708"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_2bb2825258"
FOREIGN KEY ("caja_id")
  REFERENCES "cajas" ("id")
, CONSTRAINT "fk_rails_dbb72962e2"
FOREIGN KEY ("usuario_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT "fk_rails_40afa33a13"
FOREIGN KEY ("supervisor_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT sesiones_caja_fondo_no_negativo CHECK (fondo_inicial_centavos >= 0));
CREATE INDEX "index_sesiones_caja_on_empresa_id" ON "sesiones_caja" ("empresa_id");
CREATE INDEX "index_sesiones_caja_on_usuario_id" ON "sesiones_caja" ("usuario_id");
CREATE INDEX "index_sesiones_caja_on_supervisor_id" ON "sesiones_caja" ("supervisor_id");
CREATE INDEX "index_sesiones_caja_on_caja_id" ON "sesiones_caja" ("caja_id");
CREATE UNIQUE INDEX "una_sesion_abierta" ON "sesiones_caja" ("caja_id") WHERE cerrada_at IS NULL;
CREATE TABLE "movimientos_caja" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "sesion_caja_id" integer NOT NULL, "tipo" varchar NOT NULL, "monto_centavos" integer NOT NULL, "motivo" varchar NOT NULL, "usuario_id" integer NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_d265cfa2b4"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_93583b813a"
FOREIGN KEY ("sesion_caja_id")
  REFERENCES "sesiones_caja" ("id")
, CONSTRAINT "fk_rails_7d13acfbe5"
FOREIGN KEY ("usuario_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT movimientos_caja_tipo CHECK (tipo IN ('entrada','salida')), CONSTRAINT movimientos_caja_monto_positivo CHECK (monto_centavos > 0));
CREATE INDEX "index_movimientos_caja_on_empresa_id" ON "movimientos_caja" ("empresa_id");
CREATE INDEX "index_movimientos_caja_on_sesion_caja_id" ON "movimientos_caja" ("sesion_caja_id");
CREATE INDEX "index_movimientos_caja_on_usuario_id" ON "movimientos_caja" ("usuario_id");
CREATE TABLE "facturas" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "tienda_id" integer NOT NULL, "sesion_caja_id" integer NOT NULL, "cai_rango_id" integer NOT NULL, "tipo_documento" varchar DEFAULT '01' NOT NULL, "numero" varchar NOT NULL, "cliente_id" integer, "cliente_nombre" varchar DEFAULT 'CONSUMIDOR FINAL' NOT NULL, "cliente_rtn" varchar, "cliente_identidad" varchar, "orden_compra_exenta" varchar, "constancia_exonerado" varchar, "registro_sag" varchar, "subtotal_exento_centavos" integer DEFAULT 0 NOT NULL, "subtotal_exonerado_centavos" integer DEFAULT 0 NOT NULL, "subtotal_g15_centavos" integer DEFAULT 0 NOT NULL, "subtotal_g18_centavos" integer DEFAULT 0 NOT NULL, "isv15_centavos" integer DEFAULT 0 NOT NULL, "isv18_centavos" integer DEFAULT 0 NOT NULL, "descuento_centavos" integer DEFAULT 0 NOT NULL, "total_centavos" integer NOT NULL, "factura_referencia_id" integer, "motivo" varchar, "estado" varchar DEFAULT 'emitida' NOT NULL, "anulada_at" datetime(6), "motivo_anulacion" varchar, "usuario_id" integer NOT NULL, "documento" json NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_affd85617d"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_458bded463"
FOREIGN KEY ("tienda_id")
  REFERENCES "tiendas" ("id")
, CONSTRAINT "fk_rails_3a45909c64"
FOREIGN KEY ("sesion_caja_id")
  REFERENCES "sesiones_caja" ("id")
, CONSTRAINT "fk_rails_e3b76aa86c"
FOREIGN KEY ("cai_rango_id")
  REFERENCES "cai_rangos" ("id")
, CONSTRAINT "fk_rails_c1da424846"
FOREIGN KEY ("cliente_id")
  REFERENCES "clientes" ("id")
, CONSTRAINT "fk_rails_cab69177c4"
FOREIGN KEY ("factura_referencia_id")
  REFERENCES "facturas" ("id")
, CONSTRAINT "fk_rails_668f0772f1"
FOREIGN KEY ("usuario_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT facturas_tipo_documento CHECK (tipo_documento IN ('01','06','07')), CONSTRAINT facturas_numero_19 CHECK (length(numero) = 19), CONSTRAINT facturas_estado CHECK (estado IN ('emitida','anulada')), CONSTRAINT facturas_anulacion_completa CHECK (estado = 'emitida' OR (anulada_at IS NOT NULL AND motivo_anulacion IS NOT NULL)), CONSTRAINT facturas_documento_json CHECK (json_valid(documento)));
CREATE INDEX "index_facturas_on_cai_rango_id" ON "facturas" ("cai_rango_id");
CREATE INDEX "index_facturas_on_cliente_id" ON "facturas" ("cliente_id");
CREATE INDEX "index_facturas_on_factura_referencia_id" ON "facturas" ("factura_referencia_id");
CREATE INDEX "index_facturas_on_usuario_id" ON "facturas" ("usuario_id");
CREATE UNIQUE INDEX "index_facturas_on_empresa_id_and_numero" ON "facturas" ("empresa_id", "numero");
CREATE INDEX "idx_facturas_tienda_fecha" ON "facturas" ("tienda_id", "created_at");
CREATE INDEX "idx_facturas_sesion" ON "facturas" ("sesion_caja_id");
CREATE TABLE "factura_items" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "factura_id" integer NOT NULL, "producto_id" integer, "descripcion" varchar NOT NULL, "cantidad_milesimas" integer NOT NULL, "precio_unit_centavos" integer NOT NULL, "descuento_centavos" integer DEFAULT 0 NOT NULL, "costo_unit_centavos" integer DEFAULT 0 NOT NULL, "tipo_isv" varchar NOT NULL, "total_centavos" integer NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_ba818e9be4"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_e5022d9810"
FOREIGN KEY ("factura_id")
  REFERENCES "facturas" ("id")
 ON DELETE CASCADE, CONSTRAINT "fk_rails_92d0351326"
FOREIGN KEY ("producto_id")
  REFERENCES "productos" ("id")
, CONSTRAINT factura_items_tipo_isv CHECK (tipo_isv IN ('g15','g18','exento','exonerado')), CONSTRAINT factura_items_cantidad_positiva CHECK (cantidad_milesimas > 0));
CREATE INDEX "index_factura_items_on_empresa_id" ON "factura_items" ("empresa_id");
CREATE INDEX "idx_items_factura" ON "factura_items" ("factura_id");
CREATE INDEX "index_factura_items_on_producto_id" ON "factura_items" ("producto_id");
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
/* v_ventas_diarias(empresa_id,tienda_id,fecha,num_facturas,exento,exonerado,gravado15,gravado18,isv15,isv18,descuentos,total) */
/* v_ventas_diarias(empresa_id,tienda_id,fecha,num_facturas,exento,exonerado,gravado15,gravado18,isv15,isv18,descuentos,total) */;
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
/* v_notas_credito_diarias(empresa_id,tienda_id,fecha,num_notas,exento,exonerado,gravado15,gravado18,isv15,isv18,descuentos,total) */
/* v_notas_credito_diarias(empresa_id,tienda_id,fecha,num_notas,exento,exonerado,gravado15,gravado18,isv15,isv18,descuentos,total) */;
CREATE TABLE "active_storage_blobs" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "key" varchar NOT NULL, "filename" varchar NOT NULL, "content_type" varchar, "metadata" text, "service_name" varchar NOT NULL, "byte_size" bigint NOT NULL, "checksum" varchar, "created_at" datetime(6) NOT NULL);
CREATE UNIQUE INDEX "index_active_storage_blobs_on_key" ON "active_storage_blobs" ("key");
CREATE TABLE "active_storage_attachments" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "name" varchar NOT NULL, "record_type" varchar NOT NULL, "record_id" bigint NOT NULL, "blob_id" bigint NOT NULL, "created_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_c3b3935057"
FOREIGN KEY ("blob_id")
  REFERENCES "active_storage_blobs" ("id")
);
CREATE INDEX "index_active_storage_attachments_on_blob_id" ON "active_storage_attachments" ("blob_id");
CREATE UNIQUE INDEX "index_active_storage_attachments_uniqueness" ON "active_storage_attachments" ("record_type", "record_id", "name", "blob_id");
CREATE TABLE "active_storage_variant_records" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "blob_id" bigint NOT NULL, "variation_digest" varchar NOT NULL, CONSTRAINT "fk_rails_993965df05"
FOREIGN KEY ("blob_id")
  REFERENCES "active_storage_blobs" ("id")
);
CREATE UNIQUE INDEX "index_active_storage_variant_records_uniqueness" ON "active_storage_variant_records" ("blob_id", "variation_digest");
CREATE TABLE "ordenes_consumo" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "bodega_id" integer NOT NULL, "usuario_id" integer, "numero" integer NOT NULL, "nota" text, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_e3f4d5a014"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_f9e530a6b4"
FOREIGN KEY ("bodega_id")
  REFERENCES "bodegas" ("id")
, CONSTRAINT "fk_rails_13eb1e2cb5"
FOREIGN KEY ("usuario_id")
  REFERENCES "usuarios" ("id")
);
CREATE INDEX "index_ordenes_consumo_on_empresa_id" ON "ordenes_consumo" ("empresa_id");
CREATE INDEX "index_ordenes_consumo_on_bodega_id" ON "ordenes_consumo" ("bodega_id");
CREATE INDEX "index_ordenes_consumo_on_usuario_id" ON "ordenes_consumo" ("usuario_id");
CREATE UNIQUE INDEX "index_ordenes_consumo_on_empresa_id_and_numero" ON "ordenes_consumo" ("empresa_id", "numero");
CREATE TABLE "receta_items" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "producto_id" integer NOT NULL, "insumo_id" integer NOT NULL, "cantidad_milesimas" integer NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_7d3b1a5b29"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_731e53476b"
FOREIGN KEY ("producto_id")
  REFERENCES "productos" ("id")
, CONSTRAINT "fk_rails_7cc4be670f"
FOREIGN KEY ("insumo_id")
  REFERENCES "productos" ("id")
, CONSTRAINT receta_items_cantidad_positiva CHECK (cantidad_milesimas > 0), CONSTRAINT receta_items_no_se_contiene CHECK (producto_id <> insumo_id));
CREATE INDEX "index_receta_items_on_empresa_id" ON "receta_items" ("empresa_id");
CREATE INDEX "index_receta_items_on_producto_id" ON "receta_items" ("producto_id");
CREATE INDEX "index_receta_items_on_insumo_id" ON "receta_items" ("insumo_id");
CREATE UNIQUE INDEX "index_receta_items_on_producto_id_and_insumo_id" ON "receta_items" ("producto_id", "insumo_id");
CREATE TABLE "movimientos_inventario" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "bodega_id" integer NOT NULL, "producto_id" integer NOT NULL, "tipo" varchar NOT NULL, "cantidad_milesimas" integer NOT NULL, "costo_unit_centavos" integer DEFAULT 0 NOT NULL, "referencia" varchar, "proveedor" varchar, "nota" text, "usuario_id" integer, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, "compra_id" integer, "orden_consumo_id" integer, CONSTRAINT "fk_rails_0bb6f7807d"
FOREIGN KEY ("compra_id")
  REFERENCES "compras" ("id")
, CONSTRAINT "fk_rails_d8c5309f31"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_8f4b48b026"
FOREIGN KEY ("bodega_id")
  REFERENCES "bodegas" ("id")
, CONSTRAINT "fk_rails_bc9f47aaf0"
FOREIGN KEY ("producto_id")
  REFERENCES "productos" ("id")
, CONSTRAINT "fk_rails_f8f1cb66e2"
FOREIGN KEY ("usuario_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT "fk_rails_b6532c287e"
FOREIGN KEY ("orden_consumo_id")
  REFERENCES "ordenes_consumo" ("id")
, CONSTRAINT movimientos_inventario_costo_no_negativo CHECK (costo_unit_centavos >= 0), CONSTRAINT movimientos_inventario_tipo CHECK (tipo IN ('compra','venta','ajuste','traslado_salida','traslado_entrada','devolucion','anulacion','consumo')), CONSTRAINT movimientos_inventario_signo CHECK ((tipo IN ('compra','traslado_entrada','devolucion') AND cantidad_milesimas > 0) OR (tipo IN ('venta','traslado_salida','consumo') AND cantidad_milesimas < 0) OR (tipo IN ('ajuste','anulacion') AND cantidad_milesimas <> 0)));
CREATE INDEX "index_movimientos_inventario_on_empresa_id" ON "movimientos_inventario" ("empresa_id");
CREATE INDEX "index_movimientos_inventario_on_bodega_id" ON "movimientos_inventario" ("bodega_id");
CREATE INDEX "index_movimientos_inventario_on_usuario_id" ON "movimientos_inventario" ("usuario_id");
CREATE INDEX "idx_kardex" ON "movimientos_inventario" ("producto_id", "created_at");
CREATE INDEX "index_movimientos_inventario_on_compra_id" ON "movimientos_inventario" ("compra_id");
CREATE INDEX "index_movimientos_inventario_on_orden_consumo_id" ON "movimientos_inventario" ("orden_consumo_id");
CREATE TABLE "proveedores" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "codigo" varchar NOT NULL, "nombre" varchar NOT NULL, "rtn" varchar, "telefono" varchar, "contacto" varchar, "notas" text, "activo" boolean DEFAULT TRUE NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_8c3858dff1"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
);
CREATE INDEX "index_proveedores_on_empresa_id" ON "proveedores" ("empresa_id");
CREATE UNIQUE INDEX "index_proveedores_on_empresa_id_and_codigo" ON "proveedores" ("empresa_id", "codigo");
CREATE INDEX "index_proveedores_on_empresa_id_and_nombre" ON "proveedores" ("empresa_id", "nombre");
CREATE TABLE "compras" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "bodega_id" integer NOT NULL, "usuario_id" integer, "proveedor" varchar NOT NULL, "referencia" varchar, "nota" text, "total_centavos" integer DEFAULT 0 NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, "proveedor_id" integer, CONSTRAINT "fk_rails_66ab448246"
FOREIGN KEY ("usuario_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT "fk_rails_f2c5ada2a6"
FOREIGN KEY ("bodega_id")
  REFERENCES "bodegas" ("id")
, CONSTRAINT "fk_rails_f085fd32d1"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_d4bb118dc8"
FOREIGN KEY ("proveedor_id")
  REFERENCES "proveedores" ("id")
, CONSTRAINT compras_total_no_negativo CHECK (total_centavos >= 0));
CREATE INDEX "index_compras_on_empresa_id" ON "compras" ("empresa_id");
CREATE INDEX "index_compras_on_bodega_id" ON "compras" ("bodega_id");
CREATE INDEX "index_compras_on_usuario_id" ON "compras" ("usuario_id");
CREATE INDEX "index_compras_on_proveedor_id" ON "compras" ("proveedor_id");
CREATE TABLE "productos" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "codigo" varchar NOT NULL, "nombre" varchar NOT NULL, "categoria" varchar, "unidad" varchar DEFAULT 'UND' NOT NULL, "precio_centavos" integer NOT NULL, "costo_centavos" integer DEFAULT 0 NOT NULL, "tipo_isv" varchar DEFAULT 'g15' NOT NULL, "stock_minimo_milesimas" integer DEFAULT 0 NOT NULL, "activo" boolean DEFAULT TRUE NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, "servicio" boolean DEFAULT FALSE NOT NULL, "medida" varchar, "condicion" varchar, CONSTRAINT "fk_rails_13912b8930"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT productos_precio_no_negativo CHECK (precio_centavos >= 0), CONSTRAINT productos_costo_no_negativo CHECK (costo_centavos >= 0), CONSTRAINT productos_tipo_isv CHECK (tipo_isv IN ('g15','g18','exento')), CONSTRAINT productos_activo_bool CHECK (activo IN (0,1)), CONSTRAINT productos_condicion CHECK (condicion IS NULL OR condicion IN ('nueva','usada')));
CREATE UNIQUE INDEX "index_productos_on_empresa_id_and_codigo" ON "productos" ("empresa_id", "codigo");
CREATE INDEX "idx_productos_nombre" ON "productos" ("empresa_id", "nombre");
CREATE INDEX "index_productos_on_empresa_id_and_medida" ON "productos" ("empresa_id", "medida");
CREATE TABLE "conteos_inventario" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "bodega_id" integer NOT NULL, "estado" varchar DEFAULT 'abierto' NOT NULL, "iniciado_por_id" integer NOT NULL, "cerrado_at" datetime(6), "aplicado_por_id" integer, "aplicado_at" datetime(6), "nota" text, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_fd04c59028"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_4fc2b05185"
FOREIGN KEY ("bodega_id")
  REFERENCES "bodegas" ("id")
, CONSTRAINT "fk_rails_30066edc19"
FOREIGN KEY ("iniciado_por_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT "fk_rails_92f54cb12b"
FOREIGN KEY ("aplicado_por_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT conteos_inventario_estado CHECK (estado IN ('abierto','cerrado','aplicado','cancelado')), CONSTRAINT conteos_inventario_cerrado CHECK (estado IN ('abierto','cancelado') OR cerrado_at IS NOT NULL), CONSTRAINT conteos_inventario_aplicado CHECK (estado <> 'aplicado' OR (aplicado_at IS NOT NULL AND aplicado_por_id IS NOT NULL)));
CREATE INDEX "index_conteos_inventario_on_empresa_id" ON "conteos_inventario" ("empresa_id");
CREATE INDEX "index_conteos_inventario_on_bodega_id" ON "conteos_inventario" ("bodega_id");
CREATE INDEX "index_conteos_inventario_on_iniciado_por_id" ON "conteos_inventario" ("iniciado_por_id");
CREATE INDEX "index_conteos_inventario_on_aplicado_por_id" ON "conteos_inventario" ("aplicado_por_id");
CREATE INDEX "idx_on_empresa_id_bodega_id_estado_a7ab08f937" ON "conteos_inventario" ("empresa_id", "bodega_id", "estado");
CREATE TABLE "conteo_lineas" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "conteo_inventario_id" integer NOT NULL, "producto_id" integer NOT NULL, "contado_milesimas" integer DEFAULT 0 NOT NULL, "sistema_milesimas" integer, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_e47aaa145a"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_39be26cd2b"
FOREIGN KEY ("conteo_inventario_id")
  REFERENCES "conteos_inventario" ("id")
, CONSTRAINT "fk_rails_e910c402ae"
FOREIGN KEY ("producto_id")
  REFERENCES "productos" ("id")
, CONSTRAINT conteo_lineas_contado_no_negativo CHECK (contado_milesimas >= 0));
CREATE INDEX "index_conteo_lineas_on_empresa_id" ON "conteo_lineas" ("empresa_id");
CREATE INDEX "index_conteo_lineas_on_conteo_inventario_id" ON "conteo_lineas" ("conteo_inventario_id");
CREATE INDEX "index_conteo_lineas_on_producto_id" ON "conteo_lineas" ("producto_id");
CREATE UNIQUE INDEX "index_conteo_lineas_on_conteo_inventario_id_and_producto_id" ON "conteo_lineas" ("conteo_inventario_id", "producto_id");
CREATE TABLE "cajas_chicas" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "tienda_id" integer NOT NULL, "fondo_centavos" integer NOT NULL, "activa" boolean DEFAULT TRUE NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_0fb3e79ffb"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_bcd6fef116"
FOREIGN KEY ("tienda_id")
  REFERENCES "tiendas" ("id")
, CONSTRAINT cajas_chicas_fondo_positivo CHECK (fondo_centavos > 0));
CREATE INDEX "index_cajas_chicas_on_empresa_id" ON "cajas_chicas" ("empresa_id");
CREATE UNIQUE INDEX "index_cajas_chicas_on_tienda_id" ON "cajas_chicas" ("tienda_id");
CREATE TABLE "movimientos_caja_chica" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "caja_chica_id" integer NOT NULL, "usuario_id" integer NOT NULL, "movimiento_caja_id" integer, "tipo" varchar NOT NULL, "categoria" varchar, "monto_centavos" integer NOT NULL, "descripcion" varchar NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_07876ca75b"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_0192635f84"
FOREIGN KEY ("caja_chica_id")
  REFERENCES "cajas_chicas" ("id")
, CONSTRAINT "fk_rails_3d43f593a2"
FOREIGN KEY ("usuario_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT "fk_rails_cbae0e58c6"
FOREIGN KEY ("movimiento_caja_id")
  REFERENCES "movimientos_caja" ("id")
, CONSTRAINT movimientos_caja_chica_tipo CHECK (tipo IN ('gasto','reposicion','ajuste')), CONSTRAINT movimientos_caja_chica_monto CHECK ((tipo IN ('gasto','reposicion') AND monto_centavos > 0) OR (tipo = 'ajuste' AND monto_centavos <> 0)), CONSTRAINT movimientos_caja_chica_categoria CHECK (tipo <> 'gasto' OR categoria IS NOT NULL));
CREATE INDEX "index_movimientos_caja_chica_on_empresa_id" ON "movimientos_caja_chica" ("empresa_id");
CREATE INDEX "index_movimientos_caja_chica_on_caja_chica_id" ON "movimientos_caja_chica" ("caja_chica_id");
CREATE INDEX "index_movimientos_caja_chica_on_usuario_id" ON "movimientos_caja_chica" ("usuario_id");
CREATE INDEX "index_movimientos_caja_chica_on_movimiento_caja_id" ON "movimientos_caja_chica" ("movimiento_caja_id");
CREATE INDEX "index_movimientos_caja_chica_on_caja_chica_id_and_created_at" ON "movimientos_caja_chica" ("caja_chica_id", "created_at");
CREATE TABLE "suscripciones" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "prueba_hasta" date, "pagado_hasta" date, "monto_mensual_centavos" integer DEFAULT 0 NOT NULL, "ciclo_meses" integer DEFAULT 1 NOT NULL, "suspendida_manual" boolean DEFAULT FALSE NOT NULL, "notas" text, "implementacion_centavos" integer DEFAULT 0 NOT NULL, "implementacion_notas" text, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, "ultimo_aviso" varchar, CONSTRAINT "fk_rails_d6c1033085"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT suscripciones_implementacion_no_negativa CHECK (implementacion_centavos >= 0), CONSTRAINT suscripciones_monto_no_negativo CHECK (monto_mensual_centavos >= 0), CONSTRAINT suscripciones_ciclo CHECK (ciclo_meses IN (1, 12)), CONSTRAINT suscripciones_suspendida_bool CHECK (suspendida_manual IN (0,1)));
CREATE UNIQUE INDEX "index_suscripciones_on_empresa_id" ON "suscripciones" ("empresa_id");
CREATE TABLE "pagos_suscripcion" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "suscripcion_id" integer NOT NULL, "empresa_id" integer NOT NULL, "registrado_por_id" integer, "monto_centavos" integer NOT NULL, "pagado_el" date NOT NULL, "meses" integer NOT NULL, "metodo" varchar NOT NULL, "referencia" varchar, "nota" text, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_2b1a8748cb"
FOREIGN KEY ("suscripcion_id")
  REFERENCES "suscripciones" ("id")
, CONSTRAINT "fk_rails_83634b7156"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_0b68054720"
FOREIGN KEY ("registrado_por_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT pagos_suscripcion_monto_positivo CHECK (monto_centavos > 0), CONSTRAINT pagos_suscripcion_meses CHECK (meses BETWEEN 1 AND 24), CONSTRAINT pagos_suscripcion_metodo CHECK (metodo IN ('transferencia','deposito','efectivo','otro')));
CREATE INDEX "index_pagos_suscripcion_on_suscripcion_id" ON "pagos_suscripcion" ("suscripcion_id");
CREATE INDEX "index_pagos_suscripcion_on_empresa_id" ON "pagos_suscripcion" ("empresa_id");
CREATE INDEX "index_pagos_suscripcion_on_registrado_por_id" ON "pagos_suscripcion" ("registrado_por_id");
CREATE TABLE "pagos_implementacion" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "suscripcion_id" integer NOT NULL, "empresa_id" integer NOT NULL, "registrado_por_id" integer, "monto_centavos" integer NOT NULL, "pagado_el" date NOT NULL, "metodo" varchar NOT NULL, "referencia" varchar, "nota" text, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_60b6939985"
FOREIGN KEY ("suscripcion_id")
  REFERENCES "suscripciones" ("id")
, CONSTRAINT "fk_rails_2816d6492d"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_cd1a8f7bad"
FOREIGN KEY ("registrado_por_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT pagos_implementacion_monto_positivo CHECK (monto_centavos > 0), CONSTRAINT pagos_implementacion_metodo CHECK (metodo IN ('transferencia','deposito','efectivo','otro')));
CREATE INDEX "index_pagos_implementacion_on_suscripcion_id" ON "pagos_implementacion" ("suscripcion_id");
CREATE INDEX "index_pagos_implementacion_on_empresa_id" ON "pagos_implementacion" ("empresa_id");
CREATE INDEX "index_pagos_implementacion_on_registrado_por_id" ON "pagos_implementacion" ("registrado_por_id");
CREATE TABLE "accesos_soporte" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "usuario_id" integer NOT NULL, "empresa_id" integer NOT NULL, "motivo" varchar NOT NULL, "inicio_at" datetime(6) NOT NULL, "fin_at" datetime(6), "ip_address" varchar, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_d4dd650f37"
FOREIGN KEY ("usuario_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT "fk_rails_76f3f87b27"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
);
CREATE INDEX "index_accesos_soporte_on_usuario_id" ON "accesos_soporte" ("usuario_id");
CREATE INDEX "index_accesos_soporte_on_empresa_id" ON "accesos_soporte" ("empresa_id");
CREATE TABLE "cotizaciones" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "tienda_id" integer NOT NULL, "caja_id" integer, "usuario_id" integer NOT NULL, "cliente_id" integer, "factura_id" integer, "numero" integer NOT NULL, "estado" varchar DEFAULT 'abierta' NOT NULL, "cliente_nombre" varchar DEFAULT 'CONSUMIDOR FINAL' NOT NULL, "cliente_rtn" varchar, "cliente_identidad" varchar, "vence_el" date NOT NULL, "subtotal_exento_centavos" integer DEFAULT 0 NOT NULL, "subtotal_exonerado_centavos" integer DEFAULT 0 NOT NULL, "subtotal_g15_centavos" integer DEFAULT 0 NOT NULL, "subtotal_g18_centavos" integer DEFAULT 0 NOT NULL, "isv15_centavos" integer DEFAULT 0 NOT NULL, "isv18_centavos" integer DEFAULT 0 NOT NULL, "descuento_centavos" integer DEFAULT 0 NOT NULL, "total_centavos" integer NOT NULL, "notas" text, "facturada_at" datetime(6), "cancelada_at" datetime(6), "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_f133725bb2"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_6fdffe524a"
FOREIGN KEY ("tienda_id")
  REFERENCES "tiendas" ("id")
, CONSTRAINT "fk_rails_3888da5ea4"
FOREIGN KEY ("caja_id")
  REFERENCES "cajas" ("id")
, CONSTRAINT "fk_rails_4d1af93176"
FOREIGN KEY ("usuario_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT "fk_rails_54a36869dd"
FOREIGN KEY ("cliente_id")
  REFERENCES "clientes" ("id")
, CONSTRAINT "fk_rails_695ca0e82d"
FOREIGN KEY ("factura_id")
  REFERENCES "facturas" ("id")
, CONSTRAINT cotizaciones_numero_positivo CHECK (numero > 0), CONSTRAINT cotizaciones_estado CHECK (estado IN ('abierta','facturada','cancelada')), CONSTRAINT cotizaciones_rtn_14 CHECK (cliente_rtn IS NULL OR length(cliente_rtn) = 14), CONSTRAINT cotizaciones_identidad_13 CHECK (cliente_identidad IS NULL OR length(cliente_identidad) = 13), CONSTRAINT cotizaciones_total_positivo CHECK (total_centavos > 0), CONSTRAINT cotizaciones_montos_no_negativos CHECK (subtotal_exento_centavos >= 0 AND subtotal_exonerado_centavos >= 0 AND subtotal_g15_centavos >= 0 AND subtotal_g18_centavos >= 0 AND isv15_centavos >= 0 AND isv18_centavos >= 0 AND descuento_centavos >= 0), CONSTRAINT cotizaciones_transicion_consistente CHECK ((estado = 'abierta' AND factura_id IS NULL AND facturada_at IS NULL AND cancelada_at IS NULL) OR (estado = 'facturada' AND factura_id IS NOT NULL AND facturada_at IS NOT NULL AND cancelada_at IS NULL) OR (estado = 'cancelada' AND factura_id IS NULL AND facturada_at IS NULL AND cancelada_at IS NOT NULL)));
CREATE INDEX "index_cotizaciones_on_caja_id" ON "cotizaciones" ("caja_id");
CREATE INDEX "index_cotizaciones_on_usuario_id" ON "cotizaciones" ("usuario_id");
CREATE INDEX "index_cotizaciones_on_cliente_id" ON "cotizaciones" ("cliente_id");
CREATE UNIQUE INDEX "index_cotizaciones_on_empresa_id_and_numero" ON "cotizaciones" ("empresa_id", "numero");
CREATE INDEX "idx_cotizaciones_tienda_estado_fecha" ON "cotizaciones" ("tienda_id", "estado", "created_at");
CREATE UNIQUE INDEX "idx_cotizaciones_factura_unica" ON "cotizaciones" ("factura_id") WHERE factura_id IS NOT NULL;
CREATE TABLE "cotizacion_items" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "cotizacion_id" integer NOT NULL, "producto_id" integer NOT NULL, "descripcion" varchar NOT NULL, "unidad" varchar DEFAULT 'UND' NOT NULL, "tipo_isv" varchar NOT NULL, "cantidad_milesimas" integer NOT NULL, "precio_unit_centavos" integer NOT NULL, "descuento_centavos" integer DEFAULT 0 NOT NULL, "total_centavos" integer NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_c1a0b0f5b4"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_cee3403c1e"
FOREIGN KEY ("cotizacion_id")
  REFERENCES "cotizaciones" ("id")
 ON DELETE CASCADE, CONSTRAINT "fk_rails_bff37804f9"
FOREIGN KEY ("producto_id")
  REFERENCES "productos" ("id")
, CONSTRAINT cotizacion_items_tipo_isv CHECK (tipo_isv IN ('g15','g18','exento')), CONSTRAINT cotizacion_items_cantidad_positiva CHECK (cantidad_milesimas > 0), CONSTRAINT cotizacion_items_montos_no_negativos CHECK (precio_unit_centavos >= 0 AND descuento_centavos >= 0 AND total_centavos >= 0));
CREATE INDEX "index_cotizacion_items_on_empresa_id" ON "cotizacion_items" ("empresa_id");
CREATE INDEX "idx_items_cotizacion" ON "cotizacion_items" ("cotizacion_id");
CREATE INDEX "index_cotizacion_items_on_producto_id" ON "cotizacion_items" ("producto_id");
CREATE TABLE "usuarios" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "nombre" varchar NOT NULL, "email" varchar COLLATE "NOCASE" NOT NULL, "password_digest" varchar NOT NULL, "activo" boolean DEFAULT TRUE NOT NULL, "plataforma" boolean DEFAULT FALSE NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, "ultimo_acceso_at" datetime(6), "clave_creada_at" datetime(6), "invitado_at" datetime(6), "pin_digest" varchar, "pin_intentos_fallidos" integer DEFAULT 0 NOT NULL, "pin_bloqueado_hasta" datetime(6), CONSTRAINT usuarios_activo_bool CHECK (activo IN (0,1)), CONSTRAINT usuarios_plataforma_bool CHECK (plataforma IN (0,1)), CONSTRAINT usuarios_pin_intentos_no_negativos CHECK (pin_intentos_fallidos >= 0));
CREATE UNIQUE INDEX "index_usuarios_on_email" ON "usuarios" ("email");
CREATE TABLE "autorizaciones_descuento" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "factura_id" integer NOT NULL, "autorizado_por_id" integer NOT NULL, "usuario_id" integer NOT NULL, "porcentaje" integer NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_f279ba4cab"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_17b7024883"
FOREIGN KEY ("factura_id")
  REFERENCES "facturas" ("id")
, CONSTRAINT "fk_rails_d3fe7bc0d0"
FOREIGN KEY ("autorizado_por_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT "fk_rails_d9b34d4cb6"
FOREIGN KEY ("usuario_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT autorizaciones_descuento_porcentaje CHECK (porcentaje BETWEEN 0 AND 100));
CREATE INDEX "index_autorizaciones_descuento_on_empresa_id" ON "autorizaciones_descuento" ("empresa_id");
CREATE UNIQUE INDEX "index_autorizaciones_descuento_on_factura_id" ON "autorizaciones_descuento" ("factura_id");
CREATE INDEX "index_autorizaciones_descuento_on_autorizado_por_id" ON "autorizaciones_descuento" ("autorizado_por_id");
CREATE INDEX "index_autorizaciones_descuento_on_usuario_id" ON "autorizaciones_descuento" ("usuario_id");
CREATE TABLE "recibos" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "tienda_id" integer NOT NULL, "caja_id" integer NOT NULL, "sesion_caja_id" integer NOT NULL, "usuario_id" integer NOT NULL, "cliente_id" integer, "factura_id" integer, "numero" integer NOT NULL, "referencia" varchar NOT NULL, "estado" varchar DEFAULT 'pendiente' NOT NULL, "cliente_nombre" varchar DEFAULT 'CONSUMIDOR FINAL' NOT NULL, "cliente_rtn" varchar, "cliente_identidad" varchar, "subtotal_exento_centavos" integer DEFAULT 0 NOT NULL, "subtotal_exonerado_centavos" integer DEFAULT 0 NOT NULL, "subtotal_g15_centavos" integer DEFAULT 0 NOT NULL, "subtotal_g18_centavos" integer DEFAULT 0 NOT NULL, "isv15_centavos" integer DEFAULT 0 NOT NULL, "isv18_centavos" integer DEFAULT 0 NOT NULL, "descuento_centavos" integer DEFAULT 0 NOT NULL, "total_centavos" integer NOT NULL, "forma" varchar NOT NULL, "efectivo_recibido_centavos" integer, "vuelto_centavos" integer, "referencia_pago" varchar, "token_cobro" varchar, "descuento_autorizado_por_id" integer, "descuento_porcentaje" integer, "facturado_at" datetime(6), "anulado_at" datetime(6), "anulado_por_id" integer, "motivo_anulacion" varchar, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_05599dbaa0"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_7e539edebc"
FOREIGN KEY ("tienda_id")
  REFERENCES "tiendas" ("id")
, CONSTRAINT "fk_rails_7abd5da449"
FOREIGN KEY ("caja_id")
  REFERENCES "cajas" ("id")
, CONSTRAINT "fk_rails_677e6a7595"
FOREIGN KEY ("sesion_caja_id")
  REFERENCES "sesiones_caja" ("id")
, CONSTRAINT "fk_rails_31413199dd"
FOREIGN KEY ("usuario_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT "fk_rails_0984618e5f"
FOREIGN KEY ("cliente_id")
  REFERENCES "clientes" ("id")
, CONSTRAINT "fk_rails_9f2199e3b8"
FOREIGN KEY ("factura_id")
  REFERENCES "facturas" ("id")
, CONSTRAINT "fk_rails_79787d8922"
FOREIGN KEY ("descuento_autorizado_por_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT "fk_rails_913bac5f3d"
FOREIGN KEY ("anulado_por_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT recibos_numero_positivo CHECK (numero > 0), CONSTRAINT recibos_estado CHECK (estado IN ('pendiente','facturado','anulado')), CONSTRAINT recibos_facturado_con_factura CHECK ((estado = 'facturado') = (factura_id IS NOT NULL)), CONSTRAINT recibos_anulado_con_fecha CHECK (estado <> 'anulado' OR anulado_at IS NOT NULL), CONSTRAINT recibos_forma CHECK (forma IN ('efectivo','tarjeta','transferencia')), CONSTRAINT recibos_efectivo_y_vuelto CHECK ((forma = 'efectivo' AND efectivo_recibido_centavos IS NOT NULL AND vuelto_centavos IS NOT NULL AND vuelto_centavos >= 0 AND efectivo_recibido_centavos = total_centavos + vuelto_centavos) OR (forma <> 'efectivo' AND efectivo_recibido_centavos IS NULL AND vuelto_centavos IS NULL)), CONSTRAINT recibos_rtn_14 CHECK (cliente_rtn IS NULL OR length(cliente_rtn) = 14), CONSTRAINT recibos_identidad_13 CHECK (cliente_identidad IS NULL OR length(cliente_identidad) = 13), CONSTRAINT recibos_total_positivo CHECK (total_centavos > 0), CONSTRAINT recibos_descuento_porcentaje CHECK (descuento_porcentaje IS NULL OR descuento_porcentaje BETWEEN 0 AND 100), CONSTRAINT recibos_montos_no_negativos CHECK (subtotal_exento_centavos >= 0 AND subtotal_exonerado_centavos >= 0 AND subtotal_g15_centavos >= 0 AND subtotal_g18_centavos >= 0 AND isv15_centavos >= 0 AND isv18_centavos >= 0 AND descuento_centavos >= 0));
CREATE INDEX "index_recibos_on_sesion_caja_id" ON "recibos" ("sesion_caja_id");
CREATE INDEX "index_recibos_on_usuario_id" ON "recibos" ("usuario_id");
CREATE INDEX "index_recibos_on_cliente_id" ON "recibos" ("cliente_id");
CREATE INDEX "index_recibos_on_descuento_autorizado_por_id" ON "recibos" ("descuento_autorizado_por_id");
CREATE INDEX "index_recibos_on_anulado_por_id" ON "recibos" ("anulado_por_id");
CREATE UNIQUE INDEX "index_recibos_on_caja_id_and_numero" ON "recibos" ("caja_id", "numero");
CREATE UNIQUE INDEX "index_recibos_on_empresa_id_and_referencia" ON "recibos" ("empresa_id", "referencia");
CREATE UNIQUE INDEX "idx_recibos_token_cobro" ON "recibos" ("empresa_id", "token_cobro") WHERE token_cobro IS NOT NULL;
CREATE INDEX "idx_recibos_tienda_estado_fecha" ON "recibos" ("tienda_id", "estado", "created_at");
CREATE UNIQUE INDEX "idx_recibos_factura_unica" ON "recibos" ("factura_id") WHERE factura_id IS NOT NULL;
CREATE TABLE "recibo_items" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "recibo_id" integer NOT NULL, "producto_id" integer NOT NULL, "descripcion" varchar NOT NULL, "unidad" varchar DEFAULT 'UND' NOT NULL, "tipo_isv" varchar NOT NULL, "cantidad_milesimas" integer NOT NULL, "precio_unit_centavos" integer NOT NULL, "descuento_centavos" integer DEFAULT 0 NOT NULL, "costo_unit_centavos" integer DEFAULT 0 NOT NULL, "total_centavos" integer NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_c170dd8dcc"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_199e37098c"
FOREIGN KEY ("recibo_id")
  REFERENCES "recibos" ("id")
, CONSTRAINT "fk_rails_29d8defe13"
FOREIGN KEY ("producto_id")
  REFERENCES "productos" ("id")
, CONSTRAINT recibo_items_cantidad_positiva CHECK (cantidad_milesimas > 0), CONSTRAINT recibo_items_montos_no_negativos CHECK (precio_unit_centavos >= 0 AND descuento_centavos >= 0 AND costo_unit_centavos >= 0 AND total_centavos >= 0), CONSTRAINT recibo_items_tipo_isv CHECK (tipo_isv IN ('g15','g18','exento','exonerado')));
CREATE INDEX "index_recibo_items_on_empresa_id" ON "recibo_items" ("empresa_id");
CREATE INDEX "idx_items_recibo" ON "recibo_items" ("recibo_id");
CREATE INDEX "index_recibo_items_on_producto_id" ON "recibo_items" ("producto_id");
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
  b.primera_factura, b.ultima_factura, b.anuladas, b.recibos, b.recibos_centavos
FROM (
  SELECT
    s.id AS sesion_id, s.empresa_id, s.caja_id, c.tienda_id, s.usuario_id,
    date(s.abierta_at, '-6 hours') AS fecha,
    s.abierta_at, s.cerrada_at,
    s.fondo_inicial_centavos,
    COALESCE(SUM(p.monto_centavos) FILTER (WHERE p.forma = 'efectivo'),      0) + (SELECT COALESCE(SUM(r.total_centavos), 0) FROM recibos r WHERE r.sesion_caja_id = s.id AND r.estado <> 'anulado' AND r.forma = 'efectivo') AS efectivo,
    COALESCE(SUM(p.monto_centavos) FILTER (WHERE p.forma = 'tarjeta'),       0) + (SELECT COALESCE(SUM(r.total_centavos), 0) FROM recibos r WHERE r.sesion_caja_id = s.id AND r.estado <> 'anulado' AND r.forma = 'tarjeta') AS tarjeta,
    COALESCE(SUM(p.monto_centavos) FILTER (WHERE p.forma = 'transferencia'), 0) + (SELECT COALESCE(SUM(r.total_centavos), 0) FROM recibos r WHERE r.sesion_caja_id = s.id AND r.estado <> 'anulado' AND r.forma = 'transferencia') AS transferencia,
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
    (SELECT COUNT(*) FROM facturas WHERE sesion_caja_id = s.id AND tipo_documento = '01' AND estado = 'anulada') AS anuladas,
(SELECT COUNT(*) FROM recibos r WHERE r.sesion_caja_id = s.id AND r.estado <> 'anulado') AS recibos,
(SELECT COALESCE(SUM(r.total_centavos), 0) FROM recibos r
  WHERE r.sesion_caja_id = s.id AND r.estado <> 'anulado')                      AS recibos_centavos

  FROM sesiones_caja s
  JOIN cajas c ON c.id = s.caja_id
  LEFT JOIN facturas f ON f.sesion_caja_id = s.id AND f.estado = 'emitida' AND f.tipo_documento = '01'
  LEFT JOIN pagos p    ON p.factura_id = f.id AND NOT EXISTS (SELECT 1 FROM recibos rf WHERE rf.factura_id = f.id)
  GROUP BY s.id
) b
/* v_cierre_sesion(sesion_id,empresa_id,caja_id,tienda_id,usuario_id,fecha,abierta_at,cerrada_at,fondo_inicial_centavos,efectivo,tarjeta,transferencia,credito,devoluciones_efectivo,neto_movimientos,efectivo_esperado_calculado_centavos,efectivo_contado_centavos,efectivo_esperado_guardado_centavos,diferencia_centavos,primera_factura,ultima_factura,anuladas,recibos,recibos_centavos) */;
CREATE TABLE "empresas" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "razon_social" varchar NOT NULL, "nombre_comercial" varchar, "rtn" varchar, "direccion" varchar, "telefono" varchar, "email" varchar, "activa" boolean DEFAULT TRUE NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, "formato_etiqueta" varchar DEFAULT 'qr' NOT NULL, "tamano_etiqueta" varchar DEFAULT '50x25' NOT NULL, "clave_costo" varchar, "descuento_libre_pct" integer, "contabilidad_desde" date, "contabilidad_pausada_at" datetime(6), "contabilidad_barrido_at" datetime(6), CONSTRAINT empresas_rtn_14 CHECK (rtn IS NULL OR length(rtn) = 14), CONSTRAINT empresas_activa_bool CHECK (activa IN (0,1)), CONSTRAINT empresas_formato_etiqueta CHECK (formato_etiqueta IN ('qr','code128')), CONSTRAINT empresas_tamano_etiqueta CHECK (tamano_etiqueta IN ('50x25','100x50','100x150')), CONSTRAINT empresas_descuento_libre_pct CHECK (descuento_libre_pct IS NULL OR (descuento_libre_pct BETWEEN 0 AND 100)), CONSTRAINT empresas_contabilidad_desde_dia_1 CHECK (contabilidad_desde IS NULL OR strftime('%d', contabilidad_desde) = '01'));
CREATE UNIQUE INDEX "index_empresas_on_rtn" ON "empresas" ("rtn");
CREATE TABLE "membresias" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "usuario_id" integer NOT NULL, "empresa_id" integer NOT NULL, "rol" varchar NOT NULL, "tienda_id" integer, "activa" boolean DEFAULT TRUE NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_fd33c0f6b2"
FOREIGN KEY ("usuario_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT "fk_rails_26a34b3bd6"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_75f55810b4"
FOREIGN KEY ("tienda_id")
  REFERENCES "tiendas" ("id")
, CONSTRAINT membresias_activa_bool CHECK (activa IN (0,1)), CONSTRAINT membresias_rol CHECK (rol IN ('admin','supervisor','cajero','bodeguero','contador')));
CREATE INDEX "index_membresias_on_empresa_id" ON "membresias" ("empresa_id");
CREATE INDEX "index_membresias_on_tienda_id" ON "membresias" ("tienda_id");
CREATE UNIQUE INDEX "index_membresias_on_usuario_id_and_empresa_id" ON "membresias" ("usuario_id", "empresa_id");
CREATE TABLE "bitacora_plataforma" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "usuario_id" integer NOT NULL, "empresa_id" integer, "accion" varchar NOT NULL, "detalle" json DEFAULT '{}' NOT NULL, "ip_address" varchar, "created_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_35a524bd4e"
FOREIGN KEY ("usuario_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT "fk_rails_aa1fb0e18f"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT bitacora_plataforma_detalle_json CHECK (json_valid(detalle)));
CREATE INDEX "index_bitacora_plataforma_on_usuario_id" ON "bitacora_plataforma" ("usuario_id");
CREATE INDEX "index_bitacora_plataforma_on_empresa_id_and_created_at" ON "bitacora_plataforma" ("empresa_id", "created_at");
CREATE TABLE "pagos" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "factura_id" integer NOT NULL, "forma" varchar NOT NULL, "monto_centavos" integer NOT NULL, "efectivo_recibido_centavos" integer, "vuelto_centavos" integer, "referencia" varchar, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, "token_cobro" varchar, "recibo_id" integer, CONSTRAINT "fk_rails_5e27dcf97d"
FOREIGN KEY ("factura_id")
  REFERENCES "facturas" ("id")
 ON DELETE CASCADE, CONSTRAINT "fk_rails_0a29e7efd7"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_1f0a173225"
FOREIGN KEY ("recibo_id")
  REFERENCES "recibos" ("id")
, CONSTRAINT pagos_forma CHECK (forma IN ('efectivo','tarjeta','transferencia','credito')), CONSTRAINT pagos_monto_positivo CHECK (monto_centavos > 0), CONSTRAINT pagos_efectivo_y_vuelto CHECK ((efectivo_recibido_centavos IS NULL AND vuelto_centavos IS NULL) OR (forma = 'efectivo' AND efectivo_recibido_centavos IS NOT NULL AND vuelto_centavos IS NOT NULL AND vuelto_centavos >= 0 AND efectivo_recibido_centavos = monto_centavos + vuelto_centavos)));
CREATE INDEX "index_pagos_on_empresa_id" ON "pagos" ("empresa_id");
CREATE INDEX "idx_pagos_factura" ON "pagos" ("factura_id");
CREATE UNIQUE INDEX "idx_pagos_token_cobro" ON "pagos" ("empresa_id", "token_cobro") WHERE token_cobro IS NOT NULL;
CREATE INDEX "index_pagos_on_recibo_id" ON "pagos" ("recibo_id");
CREATE TABLE "cuentas_contables" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "codigo" varchar NOT NULL, "nombre" varchar NOT NULL, "tipo" varchar NOT NULL, "naturaleza" varchar NOT NULL, "padre_id" integer, "nivel" integer DEFAULT 1 NOT NULL, "acepta_movimiento" boolean DEFAULT TRUE NOT NULL, "activa" boolean DEFAULT TRUE NOT NULL, "sistema" boolean DEFAULT FALSE NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_f19d5cf6f7"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_4007ffdb9e"
FOREIGN KEY ("padre_id")
  REFERENCES "cuentas_contables" ("id")
, CONSTRAINT cuentas_contables_tipo CHECK (tipo IN ('activo','pasivo','patrimonio','ingreso','costo','gasto')), CONSTRAINT cuentas_contables_naturaleza CHECK (naturaleza IN ('deudora','acreedora')), CONSTRAINT cuentas_contables_codigo CHECK (length(codigo) BETWEEN 1 AND 20 AND codigo NOT GLOB '*[^0-9]*'), CONSTRAINT cuentas_contables_nivel CHECK (nivel BETWEEN 1 AND 8), CONSTRAINT cuentas_contables_bool CHECK (acepta_movimiento IN (0,1) AND activa IN (0,1) AND sistema IN (0,1)));
CREATE INDEX "index_cuentas_contables_on_padre_id" ON "cuentas_contables" ("padre_id");
CREATE UNIQUE INDEX "index_cuentas_contables_on_empresa_id_and_codigo" ON "cuentas_contables" ("empresa_id", "codigo");
CREATE TABLE "partidas" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "ejercicio" integer NOT NULL, "numero" integer, "fecha" date NOT NULL, "fecha_origen" date, "concepto" varchar NOT NULL, "tipo" varchar DEFAULT 'manual' NOT NULL, "estado" varchar DEFAULT 'borrador' NOT NULL, "origen_type" varchar, "origen_id" integer, "evento" varchar, "tienda_id" integer, "sesion_caja_id" integer, "revierte_partida_id" integer, "usuario_id" integer, "contabilizada_at" datetime(6), "huella" varchar, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_ce48d00a52"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_22d4b9fc42"
FOREIGN KEY ("tienda_id")
  REFERENCES "tiendas" ("id")
, CONSTRAINT "fk_rails_74774bb80e"
FOREIGN KEY ("sesion_caja_id")
  REFERENCES "sesiones_caja" ("id")
, CONSTRAINT "fk_rails_f7a03dd8ce"
FOREIGN KEY ("revierte_partida_id")
  REFERENCES "partidas" ("id")
, CONSTRAINT "fk_rails_a29386ecf8"
FOREIGN KEY ("usuario_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT partidas_tipo CHECK (tipo IN ('automatica','manual','apertura','ajuste','cierre','reversion')), CONSTRAINT partidas_estado CHECK (estado IN ('borrador','contabilizada')), CONSTRAINT partidas_origen_completo CHECK ((origen_type IS NULL) = (origen_id IS NULL) AND (origen_type IS NULL) = (evento IS NULL)), CONSTRAINT partidas_contabilizada_at CHECK ((estado = 'contabilizada') = (contabilizada_at IS NOT NULL)), CONSTRAINT partidas_numero CHECK (numero IS NULL OR (estado = 'contabilizada' AND numero > 0)), CONSTRAINT partidas_concepto CHECK (length(concepto) BETWEEN 1 AND 500));
CREATE INDEX "index_partidas_on_tienda_id" ON "partidas" ("tienda_id");
CREATE INDEX "index_partidas_on_sesion_caja_id" ON "partidas" ("sesion_caja_id");
CREATE UNIQUE INDEX "index_partidas_on_revierte_partida_id" ON "partidas" ("revierte_partida_id");
CREATE INDEX "index_partidas_on_usuario_id" ON "partidas" ("usuario_id");
CREATE INDEX "index_partidas_on_empresa_id_and_fecha" ON "partidas" ("empresa_id", "fecha");
CREATE UNIQUE INDEX "idx_partidas_origen" ON "partidas" ("empresa_id", "origen_type", "origen_id", "evento") WHERE origen_type IS NOT NULL;
CREATE UNIQUE INDEX "idx_partidas_numero" ON "partidas" ("empresa_id", "ejercicio", "numero") WHERE numero IS NOT NULL;
CREATE TABLE "partida_lineas" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "partida_id" integer NOT NULL, "cuenta_contable_id" integer NOT NULL, "debe_centavos" integer DEFAULT 0 NOT NULL, "haber_centavos" integer DEFAULT 0 NOT NULL, "tienda_id" integer, "cliente_id" integer, "proveedor_id" integer, "descripcion" varchar, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_16aedb700e"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_6096912a24"
FOREIGN KEY ("partida_id")
  REFERENCES "partidas" ("id")
, CONSTRAINT "fk_rails_78f8b5ca61"
FOREIGN KEY ("cuenta_contable_id")
  REFERENCES "cuentas_contables" ("id")
, CONSTRAINT "fk_rails_188c025db6"
FOREIGN KEY ("tienda_id")
  REFERENCES "tiendas" ("id")
, CONSTRAINT "fk_rails_03b3dab34c"
FOREIGN KEY ("cliente_id")
  REFERENCES "clientes" ("id")
, CONSTRAINT "fk_rails_7eb55aea97"
FOREIGN KEY ("proveedor_id")
  REFERENCES "proveedores" ("id")
, CONSTRAINT partida_lineas_debe_o_haber CHECK (debe_centavos >= 0 AND haber_centavos >= 0 AND ((debe_centavos = 0) <> (haber_centavos = 0))));
CREATE INDEX "index_partida_lineas_on_partida_id" ON "partida_lineas" ("partida_id");
CREATE INDEX "index_partida_lineas_on_tienda_id" ON "partida_lineas" ("tienda_id");
CREATE INDEX "index_partida_lineas_on_cliente_id" ON "partida_lineas" ("cliente_id");
CREATE INDEX "index_partida_lineas_on_proveedor_id" ON "partida_lineas" ("proveedor_id");
CREATE INDEX "idx_partida_lineas_cuenta" ON "partida_lineas" ("empresa_id", "cuenta_contable_id", "partida_id");
CREATE TABLE "cuentas_enlace" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "clave" varchar NOT NULL, "tienda_id" integer, "cuenta_contable_id" integer NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_9b8d2f0d4a"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_c3c6485d10"
FOREIGN KEY ("tienda_id")
  REFERENCES "tiendas" ("id")
, CONSTRAINT "fk_rails_dd1f6b55f2"
FOREIGN KEY ("cuenta_contable_id")
  REFERENCES "cuentas_contables" ("id")
);
CREATE INDEX "index_cuentas_enlace_on_tienda_id" ON "cuentas_enlace" ("tienda_id");
CREATE INDEX "index_cuentas_enlace_on_cuenta_contable_id" ON "cuentas_enlace" ("cuenta_contable_id");
CREATE UNIQUE INDEX idx_cuentas_enlace_clave ON cuentas_enlace (empresa_id, clave, IFNULL(tienda_id, 0));
CREATE TABLE "categorias_gasto" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "codigo" varchar NOT NULL, "nombre" varchar NOT NULL, "cuenta_contable_id" integer NOT NULL, "activa" boolean DEFAULT TRUE NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_23b631a0a9"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_4fe8fd01b1"
FOREIGN KEY ("cuenta_contable_id")
  REFERENCES "cuentas_contables" ("id")
, CONSTRAINT categorias_gasto_activa_bool CHECK (activa IN (0,1)));
CREATE INDEX "index_categorias_gasto_on_cuenta_contable_id" ON "categorias_gasto" ("cuenta_contable_id");
CREATE UNIQUE INDEX "index_categorias_gasto_on_empresa_id_and_codigo" ON "categorias_gasto" ("empresa_id", "codigo");
CREATE TABLE "errores_contabilizacion" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "origen_type" varchar NOT NULL, "origen_id" integer NOT NULL, "evento" varchar NOT NULL, "mensaje" varchar NOT NULL, "intentos" integer DEFAULT 1 NOT NULL, "resuelto_at" datetime(6), "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_9abf695204"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT errores_contabilizacion_intentos CHECK (intentos > 0));
CREATE UNIQUE INDEX "idx_errores_contabilizacion_origen" ON "errores_contabilizacion" ("empresa_id", "origen_type", "origen_id", "evento");
CREATE TRIGGER partidas_nace_en_borrador BEFORE INSERT ON partidas
WHEN NEW.estado <> 'borrador'
BEGIN SELECT RAISE(ABORT, 'partida: se crea en borrador y se contabiliza aparte'); END;
CREATE TRIGGER partidas_contabilizar BEFORE UPDATE OF estado ON partidas
WHEN OLD.estado = 'borrador' AND NEW.estado = 'contabilizada'
BEGIN
  SELECT CASE
    WHEN (SELECT COUNT(*) FROM partida_lineas WHERE partida_id = NEW.id) < 2
      THEN RAISE(ABORT, 'partida: necesita al menos dos líneas')
    WHEN (SELECT SUM(debe_centavos) FROM partida_lineas WHERE partida_id = NEW.id) <>
         (SELECT SUM(haber_centavos) FROM partida_lineas WHERE partida_id = NEW.id)
      THEN RAISE(ABORT, 'partida: no cuadra (debe <> haber)')
    WHEN (SELECT SUM(debe_centavos) FROM partida_lineas WHERE partida_id = NEW.id) <= 0
      THEN RAISE(ABORT, 'partida: el total es cero')
    WHEN EXISTS (SELECT 1 FROM partida_lineas l JOIN cuentas_contables c ON c.id = l.cuenta_contable_id
                 WHERE l.partida_id = NEW.id AND (c.acepta_movimiento = 0 OR c.empresa_id <> NEW.empresa_id
                                                  OR l.empresa_id <> NEW.empresa_id))
      THEN RAISE(ABORT, 'partida: una cuenta no acepta movimientos o es de otra empresa')
    WHEN NOT EXISTS (SELECT 1 FROM periodos_contables p
                     WHERE p.empresa_id = NEW.empresa_id AND p.estado = 'abierto'
                       AND NEW.fecha BETWEEN p.fecha_inicio AND p.fecha_fin)
      THEN RAISE(ABORT, 'partida: el mes de la fecha está cerrado o no existe')
  END;
END;
CREATE TRIGGER partidas_inmutables BEFORE UPDATE ON partidas
WHEN OLD.estado = 'contabilizada' AND NOT (
  OLD.numero IS NULL AND NEW.numero IS NOT NULL AND NEW.estado = OLD.estado AND NEW.empresa_id = OLD.empresa_id
  AND NEW.ejercicio = OLD.ejercicio AND NEW.fecha = OLD.fecha AND NEW.fecha_origen IS OLD.fecha_origen
  AND NEW.concepto = OLD.concepto AND NEW.tipo = OLD.tipo AND NEW.origen_type IS OLD.origen_type
  AND NEW.origen_id IS OLD.origen_id AND NEW.evento IS OLD.evento AND NEW.tienda_id IS OLD.tienda_id
  AND NEW.sesion_caja_id IS OLD.sesion_caja_id AND NEW.revierte_partida_id IS OLD.revierte_partida_id
  AND NEW.usuario_id IS OLD.usuario_id AND NEW.contabilizada_at = OLD.contabilizada_at AND NEW.huella IS OLD.huella
)
BEGIN SELECT RAISE(ABORT, 'partida: contabilizada, no se modifica (corrija con una partida de reversión)'); END;
CREATE TRIGGER partidas_no_se_borran BEFORE DELETE ON partidas
WHEN OLD.estado = 'contabilizada'
BEGIN SELECT RAISE(ABORT, 'partida: contabilizada, no se borra'); END;
CREATE TRIGGER partida_lineas_insertar BEFORE INSERT ON partida_lineas
BEGIN
  SELECT CASE
    WHEN (SELECT estado FROM partidas WHERE id = NEW.partida_id) = 'contabilizada'
      THEN RAISE(ABORT, 'partida: contabilizada, no se le agregan líneas')
    WHEN (SELECT empresa_id FROM partidas WHERE id = NEW.partida_id) <> NEW.empresa_id
      THEN RAISE(ABORT, 'partida: la línea es de otra empresa')
  END;
END;
CREATE TRIGGER partida_lineas_modificar BEFORE UPDATE ON partida_lineas
WHEN (SELECT estado FROM partidas WHERE id = OLD.partida_id) = 'contabilizada'
  OR (SELECT estado FROM partidas WHERE id = NEW.partida_id) = 'contabilizada'
BEGIN SELECT RAISE(ABORT, 'partida: contabilizada, sus líneas no se modifican'); END;
CREATE TRIGGER partida_lineas_borrar BEFORE DELETE ON partida_lineas
WHEN (SELECT estado FROM partidas WHERE id = OLD.partida_id) = 'contabilizada'
BEGIN SELECT RAISE(ABORT, 'partida: contabilizada, sus líneas no se borran'); END;
CREATE TABLE "partidas_kardex" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "partida_id" integer, "movimiento_inventario_id" integer NOT NULL, "tienda_id" integer NOT NULL, "valor_centavos" integer NOT NULL, "created_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_4cff75b480"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_fe78da7833"
FOREIGN KEY ("partida_id")
  REFERENCES "partidas" ("id")
, CONSTRAINT "fk_rails_7790281791"
FOREIGN KEY ("movimiento_inventario_id")
  REFERENCES "movimientos_inventario" ("id")
, CONSTRAINT "fk_rails_e94364f16c"
FOREIGN KEY ("tienda_id")
  REFERENCES "tiendas" ("id")
);
CREATE INDEX "index_partidas_kardex_on_partida_id" ON "partidas_kardex" ("partida_id");
CREATE UNIQUE INDEX "index_partidas_kardex_on_movimiento_inventario_id" ON "partidas_kardex" ("movimiento_inventario_id");
CREATE INDEX "index_partidas_kardex_on_empresa_id_and_tienda_id" ON "partidas_kardex" ("empresa_id", "tienda_id");
CREATE TABLE "periodos_contables" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "anio" integer NOT NULL, "mes" integer NOT NULL, "fecha_inicio" date NOT NULL, "fecha_fin" date NOT NULL, "estado" varchar DEFAULT 'abierto' NOT NULL, "cerrado_at" datetime(6), "cerrado_por_id" integer, "conciliacion" json DEFAULT '{}' NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, "reabierto_at" datetime(6), "reabierto_por_id" integer, "motivo_reapertura" varchar, CONSTRAINT "fk_rails_c8b4f66b57"
FOREIGN KEY ("cerrado_por_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT "fk_rails_8a104464e6"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_4e7aa2ea19"
FOREIGN KEY ("reabierto_por_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT periodos_contables_estado CHECK (estado IN ('abierto','cerrado')), CONSTRAINT periodos_contables_mes CHECK (mes BETWEEN 1 AND 12), CONSTRAINT periodos_contables_rango CHECK (fecha_fin >= fecha_inicio), CONSTRAINT periodos_contables_conciliacion_json CHECK (json_valid(conciliacion)));
CREATE INDEX "index_periodos_contables_on_cerrado_por_id" ON "periodos_contables" ("cerrado_por_id");
CREATE UNIQUE INDEX "index_periodos_contables_on_empresa_id_and_anio_and_mes" ON "periodos_contables" ("empresa_id", "anio", "mes");
CREATE INDEX "idx_on_empresa_id_fecha_inicio_fecha_fin_e707c4326e" ON "periodos_contables" ("empresa_id", "fecha_inicio", "fecha_fin");
CREATE INDEX "index_periodos_contables_on_reabierto_por_id" ON "periodos_contables" ("reabierto_por_id");
CREATE INDEX "idx_kardex_referencia" ON "movimientos_inventario" ("empresa_id", "referencia");
CREATE TRIGGER partidas_kardex_inmutables BEFORE UPDATE ON partidas_kardex
BEGIN SELECT RAISE(ABORT, 'partidas_kardex: el movimiento ya se contabilizó, no se modifica'); END;
CREATE TRIGGER partidas_kardex_no_se_borran BEFORE DELETE ON partidas_kardex
WHEN (SELECT estado FROM partidas WHERE id = OLD.partida_id) = 'contabilizada' OR OLD.partida_id IS NULL
BEGIN SELECT RAISE(ABORT, 'partidas_kardex: el movimiento ya se contabilizó, no se borra'); END;
CREATE TABLE "cuentas_bancarias" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "banco" varchar NOT NULL, "numero" varchar NOT NULL, "nombre" varchar NOT NULL, "cuenta_contable_id" integer NOT NULL, "activa" boolean DEFAULT TRUE NOT NULL, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_5864d004a0"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_7623edda75"
FOREIGN KEY ("cuenta_contable_id")
  REFERENCES "cuentas_contables" ("id")
, CONSTRAINT cuentas_bancarias_activa_bool CHECK (activa IN (0,1)), CONSTRAINT cuentas_bancarias_textos CHECK (length(banco) BETWEEN 1 AND 80 AND length(numero) BETWEEN 1 AND 40));
CREATE UNIQUE INDEX "index_cuentas_bancarias_on_empresa_id_and_cuenta_contable_id" ON "cuentas_bancarias" ("empresa_id", "cuenta_contable_id");
CREATE UNIQUE INDEX "index_cuentas_bancarias_on_empresa_id_and_banco_and_numero" ON "cuentas_bancarias" ("empresa_id", "banco", "numero");
CREATE TABLE "conciliaciones_bancarias" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "cuenta_bancaria_id" integer NOT NULL, "fecha_corte" date NOT NULL, "saldo_estado_cuenta_centavos" integer NOT NULL, "saldo_libros_centavos" integer DEFAULT 0 NOT NULL, "en_transito_centavos" integer DEFAULT 0 NOT NULL, "notas" text, "cerrada_at" datetime(6), "usuario_id" integer, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_c7a118ef68"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_6031346290"
FOREIGN KEY ("cuenta_bancaria_id")
  REFERENCES "cuentas_bancarias" ("id")
, CONSTRAINT "fk_rails_3d0bf8af58"
FOREIGN KEY ("usuario_id")
  REFERENCES "usuarios" ("id")
);
CREATE INDEX "index_conciliaciones_bancarias_on_usuario_id" ON "conciliaciones_bancarias" ("usuario_id");
CREATE UNIQUE INDEX "idx_on_cuenta_bancaria_id_fecha_corte_82fe5b8a9a" ON "conciliaciones_bancarias" ("cuenta_bancaria_id", "fecha_corte");
CREATE INDEX "index_conciliaciones_bancarias_on_empresa_id_and_fecha_corte" ON "conciliaciones_bancarias" ("empresa_id", "fecha_corte");
CREATE TABLE "movimientos_bancarios" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "cuenta_bancaria_id" integer NOT NULL, "tipo" varchar NOT NULL, "fecha" date NOT NULL, "monto_centavos" integer NOT NULL, "comision_centavos" integer DEFAULT 0 NOT NULL, "referencia" varchar, "descripcion" varchar NOT NULL, "cuenta_contrapartida_id" integer, "tienda_id" integer, "sesion_caja_id" integer, "movimiento_caja_id" integer, "conciliacion_bancaria_id" integer, "usuario_id" integer, "anulado_at" datetime(6), "motivo_anulacion" varchar, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_0ac9d96929"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_a386f46f07"
FOREIGN KEY ("cuenta_bancaria_id")
  REFERENCES "cuentas_bancarias" ("id")
, CONSTRAINT "fk_rails_e6d4add451"
FOREIGN KEY ("cuenta_contrapartida_id")
  REFERENCES "cuentas_contables" ("id")
, CONSTRAINT "fk_rails_de4dca99d3"
FOREIGN KEY ("tienda_id")
  REFERENCES "tiendas" ("id")
, CONSTRAINT "fk_rails_ca9abf906c"
FOREIGN KEY ("sesion_caja_id")
  REFERENCES "sesiones_caja" ("id")
, CONSTRAINT "fk_rails_4331bdd42d"
FOREIGN KEY ("movimiento_caja_id")
  REFERENCES "movimientos_caja" ("id")
, CONSTRAINT "fk_rails_d7586c3898"
FOREIGN KEY ("conciliacion_bancaria_id")
  REFERENCES "conciliaciones_bancarias" ("id")
, CONSTRAINT "fk_rails_5ec5a7e613"
FOREIGN KEY ("usuario_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT movimientos_bancarios_tipo CHECK (tipo IN ('deposito_caja','liquidacion_tarjetas','transferencia_recibida','abono','cargo','retiro')), CONSTRAINT movimientos_bancarios_montos CHECK (monto_centavos > 0 AND comision_centavos >= 0), CONSTRAINT movimientos_bancarios_comision CHECK (comision_centavos = 0 OR tipo = 'liquidacion_tarjetas'), CONSTRAINT movimientos_bancarios_contrapartida CHECK (tipo NOT IN ('transferencia_recibida','abono','cargo','retiro') OR cuenta_contrapartida_id IS NOT NULL), CONSTRAINT movimientos_bancarios_deposito_tienda CHECK (tipo <> 'deposito_caja' OR tienda_id IS NOT NULL), CONSTRAINT movimientos_bancarios_anulacion CHECK ((anulado_at IS NULL) = (motivo_anulacion IS NULL)), CONSTRAINT movimientos_bancarios_descripcion CHECK (length(descripcion) BETWEEN 1 AND 300));
CREATE INDEX "index_movimientos_bancarios_on_cuenta_contrapartida_id" ON "movimientos_bancarios" ("cuenta_contrapartida_id");
CREATE INDEX "index_movimientos_bancarios_on_tienda_id" ON "movimientos_bancarios" ("tienda_id");
CREATE INDEX "index_movimientos_bancarios_on_sesion_caja_id" ON "movimientos_bancarios" ("sesion_caja_id");
CREATE UNIQUE INDEX "index_movimientos_bancarios_on_movimiento_caja_id" ON "movimientos_bancarios" ("movimiento_caja_id");
CREATE INDEX "index_movimientos_bancarios_on_conciliacion_bancaria_id" ON "movimientos_bancarios" ("conciliacion_bancaria_id");
CREATE INDEX "index_movimientos_bancarios_on_usuario_id" ON "movimientos_bancarios" ("usuario_id");
CREATE INDEX "idx_movimientos_bancarios_cuenta" ON "movimientos_bancarios" ("empresa_id", "cuenta_bancaria_id", "fecha");
CREATE TRIGGER movimientos_bancarios_inmutables BEFORE UPDATE ON movimientos_bancarios
WHEN NEW.empresa_id <> OLD.empresa_id OR NEW.cuenta_bancaria_id <> OLD.cuenta_bancaria_id OR NEW.tipo <> OLD.tipo
  OR NEW.fecha <> OLD.fecha OR NEW.monto_centavos <> OLD.monto_centavos OR NEW.comision_centavos <> OLD.comision_centavos
  OR NEW.cuenta_contrapartida_id IS NOT OLD.cuenta_contrapartida_id OR NEW.tienda_id IS NOT OLD.tienda_id
  OR NEW.sesion_caja_id IS NOT OLD.sesion_caja_id OR NEW.movimiento_caja_id IS NOT OLD.movimiento_caja_id
  OR (OLD.anulado_at IS NOT NULL AND NEW.anulado_at IS NOT OLD.anulado_at)
BEGIN SELECT RAISE(ABORT, 'movimiento bancario: registrado no se modifica (anúlelo)'); END;
CREATE TRIGGER movimientos_bancarios_no_se_borran BEFORE DELETE ON movimientos_bancarios
BEGIN SELECT RAISE(ABORT, 'movimiento bancario: no se borra (anúlelo)'); END;
CREATE TABLE "documentos_proveedor" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "proveedor_id" integer, "proveedor_nombre" varchar NOT NULL, "rtn" varchar, "cai" varchar, "numero" varchar, "fecha_documento" date NOT NULL, "fecha_vencimiento" date, "tipo" varchar NOT NULL, "comprobante" varchar DEFAULT 'factura_cai' NOT NULL, "categoria_gasto_id" integer, "tienda_id" integer, "subtotal_exento_centavos" integer DEFAULT 0 NOT NULL, "subtotal_g15_centavos" integer DEFAULT 0 NOT NULL, "subtotal_g18_centavos" integer DEFAULT 0 NOT NULL, "isv15_centavos" integer DEFAULT 0 NOT NULL, "isv18_centavos" integer DEFAULT 0 NOT NULL, "total_centavos" integer NOT NULL, "condicion" varchar DEFAULT 'contado' NOT NULL, "descripcion" varchar, "de_apertura" boolean DEFAULT FALSE NOT NULL, "usuario_id" integer, "anulado_at" datetime(6), "motivo_anulacion" varchar, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_de455a461b"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_83b7717458"
FOREIGN KEY ("proveedor_id")
  REFERENCES "proveedores" ("id")
, CONSTRAINT "fk_rails_bec7835963"
FOREIGN KEY ("categoria_gasto_id")
  REFERENCES "categorias_gasto" ("id")
, CONSTRAINT "fk_rails_e9f3c5e409"
FOREIGN KEY ("tienda_id")
  REFERENCES "tiendas" ("id")
, CONSTRAINT "fk_rails_edf73ff293"
FOREIGN KEY ("usuario_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT documentos_proveedor_tipo CHECK (tipo IN ('compra_inventario','gasto')), CONSTRAINT documentos_proveedor_comprobante CHECK (comprobante IN ('factura_cai','recibo','planilla','otro')), CONSTRAINT documentos_proveedor_condicion CHECK (condicion IN ('contado','credito')), CONSTRAINT documentos_proveedor_montos CHECK (subtotal_exento_centavos >= 0 AND subtotal_g15_centavos >= 0 AND subtotal_g18_centavos >= 0 AND isv15_centavos >= 0 AND isv18_centavos >= 0 AND total_centavos > 0), CONSTRAINT documentos_proveedor_total CHECK (total_centavos = subtotal_exento_centavos + subtotal_g15_centavos + subtotal_g18_centavos + isv15_centavos + isv18_centavos), CONSTRAINT documentos_proveedor_isv_solo_con_cai CHECK (comprobante = 'factura_cai' OR (isv15_centavos = 0 AND isv18_centavos = 0)), CONSTRAINT documentos_proveedor_factura_completa CHECK (comprobante <> 'factura_cai' OR (rtn IS NOT NULL AND cai IS NOT NULL AND numero IS NOT NULL)), CONSTRAINT documentos_proveedor_categoria CHECK (tipo <> 'gasto' OR categoria_gasto_id IS NOT NULL), CONSTRAINT documentos_proveedor_rtn CHECK (rtn IS NULL OR (length(rtn) = 14 AND rtn NOT GLOB '*[^0-9]*')), CONSTRAINT documentos_proveedor_vencimiento CHECK (fecha_vencimiento IS NULL OR fecha_vencimiento >= fecha_documento), CONSTRAINT documentos_proveedor_anulacion CHECK ((anulado_at IS NULL) = (motivo_anulacion IS NULL)), CONSTRAINT documentos_proveedor_apertura_bool CHECK (de_apertura IN (0,1)));
CREATE INDEX "index_documentos_proveedor_on_proveedor_id" ON "documentos_proveedor" ("proveedor_id");
CREATE INDEX "index_documentos_proveedor_on_categoria_gasto_id" ON "documentos_proveedor" ("categoria_gasto_id");
CREATE INDEX "index_documentos_proveedor_on_tienda_id" ON "documentos_proveedor" ("tienda_id");
CREATE INDEX "index_documentos_proveedor_on_usuario_id" ON "documentos_proveedor" ("usuario_id");
CREATE INDEX "index_documentos_proveedor_on_empresa_id_and_fecha_documento" ON "documentos_proveedor" ("empresa_id", "fecha_documento");
CREATE UNIQUE INDEX "idx_documentos_proveedor_factura" ON "documentos_proveedor" ("empresa_id", "rtn", "numero") WHERE comprobante = 'factura_cai' AND anulado_at IS NULL;
CREATE TABLE "documento_proveedor_compras" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "documento_proveedor_id" integer NOT NULL, "compra_id" integer NOT NULL, "valor_centavos" integer NOT NULL, "liberado_at" datetime(6), "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_1d8bd7cd0e"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_a6309f12ef"
FOREIGN KEY ("documento_proveedor_id")
  REFERENCES "documentos_proveedor" ("id")
, CONSTRAINT "fk_rails_eafc23d318"
FOREIGN KEY ("compra_id")
  REFERENCES "compras" ("id")
, CONSTRAINT documento_proveedor_compras_valor CHECK (valor_centavos >= 0));
CREATE INDEX "index_documento_proveedor_compras_on_documento_proveedor_id" ON "documento_proveedor_compras" ("documento_proveedor_id");
CREATE UNIQUE INDEX "idx_documento_proveedor_compras_vigente" ON "documento_proveedor_compras" ("compra_id") WHERE liberado_at IS NULL;
CREATE TABLE "pagos_proveedor" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "documento_proveedor_id" integer NOT NULL, "fecha" date NOT NULL, "monto_centavos" integer NOT NULL, "medio" varchar NOT NULL, "cuenta_bancaria_id" integer, "tienda_id" integer, "sesion_caja_id" integer, "movimiento_caja_id" integer, "movimiento_caja_chica_id" integer, "referencia" varchar, "usuario_id" integer, "anulado_at" datetime(6), "motivo_anulacion" varchar, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_66521b56f4"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_1ba242457a"
FOREIGN KEY ("documento_proveedor_id")
  REFERENCES "documentos_proveedor" ("id")
, CONSTRAINT "fk_rails_982cf543e2"
FOREIGN KEY ("cuenta_bancaria_id")
  REFERENCES "cuentas_bancarias" ("id")
, CONSTRAINT "fk_rails_280a0811e6"
FOREIGN KEY ("tienda_id")
  REFERENCES "tiendas" ("id")
, CONSTRAINT "fk_rails_2fd87dd200"
FOREIGN KEY ("sesion_caja_id")
  REFERENCES "sesiones_caja" ("id")
, CONSTRAINT "fk_rails_635caa4940"
FOREIGN KEY ("movimiento_caja_id")
  REFERENCES "movimientos_caja" ("id")
, CONSTRAINT "fk_rails_4632afcb48"
FOREIGN KEY ("movimiento_caja_chica_id")
  REFERENCES "movimientos_caja_chica" ("id")
, CONSTRAINT "fk_rails_c3d85401a0"
FOREIGN KEY ("usuario_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT pagos_proveedor_monto CHECK (monto_centavos > 0), CONSTRAINT pagos_proveedor_medio CHECK (medio IN ('caja','banco','caja_chica')), CONSTRAINT pagos_proveedor_banco CHECK (medio <> 'banco' OR cuenta_bancaria_id IS NOT NULL), CONSTRAINT pagos_proveedor_tienda CHECK (medio NOT IN ('caja','caja_chica') OR tienda_id IS NOT NULL), CONSTRAINT pagos_proveedor_caja_chica CHECK (medio <> 'caja_chica' OR movimiento_caja_chica_id IS NOT NULL), CONSTRAINT pagos_proveedor_anulacion CHECK ((anulado_at IS NULL) = (motivo_anulacion IS NULL)));
CREATE INDEX "index_pagos_proveedor_on_documento_proveedor_id" ON "pagos_proveedor" ("documento_proveedor_id");
CREATE INDEX "index_pagos_proveedor_on_cuenta_bancaria_id" ON "pagos_proveedor" ("cuenta_bancaria_id");
CREATE INDEX "index_pagos_proveedor_on_tienda_id" ON "pagos_proveedor" ("tienda_id");
CREATE INDEX "index_pagos_proveedor_on_sesion_caja_id" ON "pagos_proveedor" ("sesion_caja_id");
CREATE UNIQUE INDEX "index_pagos_proveedor_on_movimiento_caja_id" ON "pagos_proveedor" ("movimiento_caja_id");
CREATE UNIQUE INDEX "index_pagos_proveedor_on_movimiento_caja_chica_id" ON "pagos_proveedor" ("movimiento_caja_chica_id");
CREATE INDEX "index_pagos_proveedor_on_usuario_id" ON "pagos_proveedor" ("usuario_id");
CREATE INDEX "index_pagos_proveedor_on_empresa_id_and_fecha" ON "pagos_proveedor" ("empresa_id", "fecha");
CREATE TABLE "declaraciones_isv" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "anio" integer NOT NULL, "mes" integer NOT NULL, "debito_15_centavos" integer DEFAULT 0 NOT NULL, "debito_18_centavos" integer DEFAULT 0 NOT NULL, "credito_centavos" integer DEFAULT 0 NOT NULL, "saldo_favor_anterior_centavos" integer DEFAULT 0 NOT NULL, "resultado_centavos" integer DEFAULT 0 NOT NULL, "detalle" json DEFAULT '{}' NOT NULL, "presentada_at" datetime(6) NOT NULL, "usuario_id" integer, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_470567d821"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_ea84545f89"
FOREIGN KEY ("usuario_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT declaraciones_isv_mes CHECK (mes BETWEEN 1 AND 12), CONSTRAINT declaraciones_isv_detalle_json CHECK (json_valid(detalle)));
CREATE INDEX "index_declaraciones_isv_on_usuario_id" ON "declaraciones_isv" ("usuario_id");
CREATE UNIQUE INDEX "index_declaraciones_isv_on_empresa_id_and_anio_and_mes" ON "declaraciones_isv" ("empresa_id", "anio", "mes");
CREATE TRIGGER documentos_proveedor_inmutables BEFORE UPDATE ON documentos_proveedor
WHEN NEW.empresa_id IS NOT OLD.empresa_id OR NEW.proveedor_id IS NOT OLD.proveedor_id OR NEW.proveedor_nombre IS NOT OLD.proveedor_nombre OR NEW.rtn IS NOT OLD.rtn OR NEW.cai IS NOT OLD.cai OR NEW.numero IS NOT OLD.numero OR NEW.fecha_documento IS NOT OLD.fecha_documento OR NEW.fecha_vencimiento IS NOT OLD.fecha_vencimiento OR NEW.tipo IS NOT OLD.tipo OR NEW.comprobante IS NOT OLD.comprobante OR NEW.categoria_gasto_id IS NOT OLD.categoria_gasto_id OR NEW.tienda_id IS NOT OLD.tienda_id OR NEW.subtotal_exento_centavos IS NOT OLD.subtotal_exento_centavos OR NEW.subtotal_g15_centavos IS NOT OLD.subtotal_g15_centavos OR NEW.subtotal_g18_centavos IS NOT OLD.subtotal_g18_centavos OR NEW.isv15_centavos IS NOT OLD.isv15_centavos OR NEW.isv18_centavos IS NOT OLD.isv18_centavos OR NEW.total_centavos IS NOT OLD.total_centavos OR NEW.condicion IS NOT OLD.condicion OR NEW.de_apertura IS NOT OLD.de_apertura OR (OLD.anulado_at IS NOT NULL AND NEW.anulado_at IS NOT OLD.anulado_at)
BEGIN SELECT RAISE(ABORT, 'documento de proveedor: registrado no se modifica (anúlelo)'); END;
CREATE TRIGGER documentos_proveedor_no_se_borran BEFORE DELETE ON documentos_proveedor
BEGIN SELECT RAISE(ABORT, 'documento de proveedor: no se borra (anúlelo)'); END;
CREATE TRIGGER pagos_proveedor_inmutables BEFORE UPDATE ON pagos_proveedor
WHEN NEW.empresa_id IS NOT OLD.empresa_id OR NEW.documento_proveedor_id IS NOT OLD.documento_proveedor_id OR NEW.fecha IS NOT OLD.fecha OR NEW.monto_centavos IS NOT OLD.monto_centavos OR NEW.medio IS NOT OLD.medio OR NEW.cuenta_bancaria_id IS NOT OLD.cuenta_bancaria_id OR NEW.tienda_id IS NOT OLD.tienda_id OR NEW.sesion_caja_id IS NOT OLD.sesion_caja_id OR NEW.movimiento_caja_id IS NOT OLD.movimiento_caja_id OR NEW.movimiento_caja_chica_id IS NOT OLD.movimiento_caja_chica_id OR (OLD.anulado_at IS NOT NULL AND NEW.anulado_at IS NOT OLD.anulado_at)
BEGIN SELECT RAISE(ABORT, 'pago a proveedor: registrado no se modifica (anúlelo)'); END;
CREATE TRIGGER pagos_proveedor_no_se_borran BEFORE DELETE ON pagos_proveedor
BEGIN SELECT RAISE(ABORT, 'pago a proveedor: no se borra (anúlelo)'); END;
CREATE TRIGGER declaraciones_isv_inmutables BEFORE UPDATE ON declaraciones_isv
BEGIN SELECT RAISE(ABORT, 'declaración de ISV: presentada no se modifica'); END;
CREATE TRIGGER declaraciones_isv_no_se_borran BEFORE DELETE ON declaraciones_isv
BEGIN SELECT RAISE(ABORT, 'declaración de ISV: presentada no se borra'); END;
CREATE TABLE "cuentas_por_cobrar" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "factura_id" integer, "cliente_id" integer, "cliente_nombre" varchar NOT NULL, "tienda_id" integer, "fecha" date NOT NULL, "vencimiento" date NOT NULL, "monto_centavos" integer NOT NULL, "origen" varchar NOT NULL, "descripcion" varchar, "usuario_id" integer, "anulada_at" datetime(6), "motivo_anulacion" varchar, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_1ba7c5cf03"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_4eaeeda549"
FOREIGN KEY ("factura_id")
  REFERENCES "facturas" ("id")
, CONSTRAINT "fk_rails_5c16bf5c72"
FOREIGN KEY ("cliente_id")
  REFERENCES "clientes" ("id")
, CONSTRAINT "fk_rails_446dde4c2c"
FOREIGN KEY ("tienda_id")
  REFERENCES "tiendas" ("id")
, CONSTRAINT "fk_rails_c346d047b8"
FOREIGN KEY ("usuario_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT cuentas_por_cobrar_monto CHECK (monto_centavos > 0), CONSTRAINT cuentas_por_cobrar_origen CHECK (origen IN ('venta','apertura')), CONSTRAINT cuentas_por_cobrar_venta_factura CHECK (origen <> 'venta' OR factura_id IS NOT NULL), CONSTRAINT cuentas_por_cobrar_vencimiento CHECK (vencimiento >= fecha), CONSTRAINT cuentas_por_cobrar_anulacion CHECK ((anulada_at IS NULL) = (motivo_anulacion IS NULL) AND (anulada_at IS NULL OR origen = 'apertura')));
CREATE INDEX "index_cuentas_por_cobrar_on_cliente_id" ON "cuentas_por_cobrar" ("cliente_id");
CREATE INDEX "index_cuentas_por_cobrar_on_tienda_id" ON "cuentas_por_cobrar" ("tienda_id");
CREATE INDEX "index_cuentas_por_cobrar_on_usuario_id" ON "cuentas_por_cobrar" ("usuario_id");
CREATE UNIQUE INDEX "idx_cuentas_por_cobrar_factura" ON "cuentas_por_cobrar" ("factura_id") WHERE factura_id IS NOT NULL AND anulada_at IS NULL;
CREATE INDEX "index_cuentas_por_cobrar_on_empresa_id_and_fecha" ON "cuentas_por_cobrar" ("empresa_id", "fecha");
CREATE TABLE "abonos_cliente" ("id" integer PRIMARY KEY AUTOINCREMENT NOT NULL, "empresa_id" integer NOT NULL, "cuenta_por_cobrar_id" integer NOT NULL, "fecha" date NOT NULL, "monto_centavos" integer NOT NULL, "medio" varchar NOT NULL, "cuenta_bancaria_id" integer, "tienda_id" integer, "sesion_caja_id" integer, "movimiento_caja_id" integer, "referencia" varchar, "usuario_id" integer, "anulado_at" datetime(6), "motivo_anulacion" varchar, "created_at" datetime(6) NOT NULL, "updated_at" datetime(6) NOT NULL, CONSTRAINT "fk_rails_84e164e08a"
FOREIGN KEY ("empresa_id")
  REFERENCES "empresas" ("id")
, CONSTRAINT "fk_rails_b7489b4957"
FOREIGN KEY ("cuenta_por_cobrar_id")
  REFERENCES "cuentas_por_cobrar" ("id")
, CONSTRAINT "fk_rails_e64c5c4c6c"
FOREIGN KEY ("cuenta_bancaria_id")
  REFERENCES "cuentas_bancarias" ("id")
, CONSTRAINT "fk_rails_3f48b842f0"
FOREIGN KEY ("tienda_id")
  REFERENCES "tiendas" ("id")
, CONSTRAINT "fk_rails_92462d0056"
FOREIGN KEY ("sesion_caja_id")
  REFERENCES "sesiones_caja" ("id")
, CONSTRAINT "fk_rails_c0df07f38f"
FOREIGN KEY ("movimiento_caja_id")
  REFERENCES "movimientos_caja" ("id")
, CONSTRAINT "fk_rails_00f08dfc99"
FOREIGN KEY ("usuario_id")
  REFERENCES "usuarios" ("id")
, CONSTRAINT abonos_cliente_monto CHECK (monto_centavos > 0), CONSTRAINT abonos_cliente_medio CHECK (medio IN ('caja','banco')), CONSTRAINT abonos_cliente_banco CHECK (medio <> 'banco' OR cuenta_bancaria_id IS NOT NULL), CONSTRAINT abonos_cliente_tienda CHECK (medio <> 'caja' OR tienda_id IS NOT NULL), CONSTRAINT abonos_cliente_anulacion CHECK ((anulado_at IS NULL) = (motivo_anulacion IS NULL)));
CREATE INDEX "index_abonos_cliente_on_cuenta_por_cobrar_id" ON "abonos_cliente" ("cuenta_por_cobrar_id");
CREATE INDEX "index_abonos_cliente_on_cuenta_bancaria_id" ON "abonos_cliente" ("cuenta_bancaria_id");
CREATE INDEX "index_abonos_cliente_on_tienda_id" ON "abonos_cliente" ("tienda_id");
CREATE INDEX "index_abonos_cliente_on_sesion_caja_id" ON "abonos_cliente" ("sesion_caja_id");
CREATE UNIQUE INDEX "index_abonos_cliente_on_movimiento_caja_id" ON "abonos_cliente" ("movimiento_caja_id");
CREATE INDEX "index_abonos_cliente_on_usuario_id" ON "abonos_cliente" ("usuario_id");
CREATE INDEX "index_abonos_cliente_on_empresa_id_and_fecha" ON "abonos_cliente" ("empresa_id", "fecha");
CREATE TRIGGER cuentas_por_cobrar_inmutables BEFORE UPDATE ON cuentas_por_cobrar
WHEN NEW.empresa_id IS NOT OLD.empresa_id OR NEW.factura_id IS NOT OLD.factura_id OR NEW.cliente_id IS NOT OLD.cliente_id OR NEW.cliente_nombre IS NOT OLD.cliente_nombre OR NEW.tienda_id IS NOT OLD.tienda_id OR NEW.fecha IS NOT OLD.fecha OR NEW.vencimiento IS NOT OLD.vencimiento OR NEW.monto_centavos IS NOT OLD.monto_centavos OR NEW.origen IS NOT OLD.origen OR (OLD.anulada_at IS NOT NULL AND NEW.anulada_at IS NOT OLD.anulada_at)
BEGIN SELECT RAISE(ABORT, 'cuenta por cobrar: registrada no se modifica'); END;
CREATE TRIGGER cuentas_por_cobrar_no_se_borran BEFORE DELETE ON cuentas_por_cobrar
BEGIN SELECT RAISE(ABORT, 'cuenta por cobrar: no se borra'); END;
CREATE TRIGGER abonos_cliente_inmutables BEFORE UPDATE ON abonos_cliente
WHEN NEW.empresa_id IS NOT OLD.empresa_id OR NEW.cuenta_por_cobrar_id IS NOT OLD.cuenta_por_cobrar_id OR NEW.fecha IS NOT OLD.fecha OR NEW.monto_centavos IS NOT OLD.monto_centavos OR NEW.medio IS NOT OLD.medio OR NEW.cuenta_bancaria_id IS NOT OLD.cuenta_bancaria_id OR NEW.tienda_id IS NOT OLD.tienda_id OR NEW.sesion_caja_id IS NOT OLD.sesion_caja_id OR NEW.movimiento_caja_id IS NOT OLD.movimiento_caja_id OR (OLD.anulado_at IS NOT NULL AND NEW.anulado_at IS NOT OLD.anulado_at)
BEGIN SELECT RAISE(ABORT, 'abono de cliente: registrado no se modifica (anúlelo)'); END;
CREATE TRIGGER abonos_cliente_no_se_borran BEFORE DELETE ON abonos_cliente
BEGIN SELECT RAISE(ABORT, 'abono de cliente: no se borra (anúlelo)'); END;
INSERT INTO "schema_migrations" (version) VALUES
('20261224000032'),
('20261224000031'),
('20261224000030'),
('20261223000029'),
('20261223000028'),
('20261223000027'),
('20261222000026'),
('20261222000025'),
('20261210000024'),
('20261210000023'),
('20261209000022'),
('20261208000021'),
('20261208000020'),
('20261206000018'),
('20261206000017'),
('20261206000016'),
('20261206000015'),
('20261206000014'),
('20261206000013'),
('20261206000012'),
('20261206000011'),
('20261206000010'),
('20261206000009'),
('20261206000008'),
('20261206000007'),
('20261206000006'),
('20261206000005'),
('20261206000004'),
('20261206000003'),
('20261206000002'),
('20261206000001');

