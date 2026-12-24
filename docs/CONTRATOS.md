# Contratos de la fundación (congelados)

Lo que la fundación deja listo para que los frentes trabajen en paralelo sin pisarse.
Una interfaz de aquí **no cambia** sin un PR de la fundación. Si un frente necesita algo distinto,
lo pide al orquestador y no lo resuelve en su rama.

Frentes: **fiscal**, **pos**, **caja**, **inventario**, **admin** (incluye la consola plataforma),
**reportes** (incluye el panel) y **ui**.

## Reglas para todos los frentes

1. **Un frente no edita** `app/models/*.rb`, `app/lib/`, `db/migrate/`, `db/structure.sql`, `test/fixtures/`,
   `test/support/*.rb` de la fundación, `test/test_helper.rb`, `Gemfile`/`Gemfile.lock`, `config/` (salvo su
   archivo de rutas y su locale; `config/importmap.rb` también es de la fundación: un pin nuevo se pide),
   `app/javascript/application.js`, ni los archivos de otro frente. Los layouts son de la fundación en su
   estructura; el frente ui puede cambiar su aspecto (clases, marcado visual) sin quitar el bucle del menú,
   el `FlashComponent` ni los ids `#empresa-activa`, `#usuario-actual`, `#empresas`, `#tiendas`.
2. **Cambios de esquema** (columna, índice, CHECK, vista): un PR pequeño `schema/<tema>` que hace el orquestador
   (migración + `db/structure.sql` + modelo + `config/locales/modelos.es.yml`). Migraciones solo hacia adelante.
3. El comportamiento que un frente agrega a un modelo va en **su concern** (tabla de abajo), no en el modelo.
4. Toda feature lleva su **prueba de aislamiento** entre empresas (`assert_aislado` / `assert_respuesta_aislada`).
5. Un criterio de `test/criterios.yml` pasa a `cumplido` solo cuando su prueba existe y pasa. Cada frente
   edita solo sus filas (`estado` y `prueba`).
6. `bin/qa` en verde antes de pedir merge. `db/structure.sql` es la fuente de verdad del esquema.
7. Dinero en centavos `INTEGER`, cantidades en milésimas `INTEGER`. Nunca float.
8. Todo cálculo fiscal pasa por `invoicehn`.

## Qué es de cada frente

| Frente | Rutas | Controladores | Vistas | Concerns de modelo | Otros archivos |
|---|---|---|---|---|---|
| fiscal | `config/routes/fiscal.rb` (`/fiscal`) | `app/controllers/fiscal/` (`Fiscal::`) | `app/views/fiscal/` | `Factura::Emision`, `FacturaItem::Linea`, `SerieDocumento::Numeracion` | `app/models/facturacion/` (adaptadores de invoicehn: `Facturacion::InvoicehnStore/Sequence/Ledger`), `FacturaPolicy`, factura de 80 mm (layout `print`) y su ruta de impresión |
| pos | `config/routes/pos.rb` (`/pos`) | `app/controllers/pos/` (`Pos::`) | `app/views/pos/` | `Pago::Cobro`, `Cliente::Facturable` | `PagoPolicy`, `ClientePolicy`, `app/javascript/controllers/pos/` |
| caja | `config/routes/caja.rb` (`/caja`) | `app/controllers/cajas/` (**`Cajas::`**, no `Caja::`: `Caja` es un modelo) | `app/views/cajas/` | `SesionCaja::Cuadre`, `MovimientoCaja::Registro` | `SesionCajaPolicy`, `MovimientoCajaPolicy` |
| inventario | `config/routes/inventario.rb` (`/inventario`) | `app/controllers/inventario/` (`Inventario::`) | `app/views/inventario/` | `Producto::Inventariable`, `Existencia::Stock`, `MovimientoInventario::Consulta`, `Bodega::Almacen` | `ProductoPolicy`, `BodegaPolicy`, `ExistenciaPolicy` |
| admin | `config/routes/admin.rb` (`/admin`) y `config/routes/plataforma.rb` (`/plataforma`) | `app/controllers/admin/` (`Admin::`), `app/controllers/plataforma/` (`Plataforma::`) | `app/views/admin/`, `app/views/plataforma/` | `Empresa::`, `Tienda::`, `Usuario::`, `Membresia::`, `Caja::`, `CaiRango::Administracion` | Políticas de esos modelos |
| reportes | `config/routes/reportes.rb` (`/reportes`) | `app/controllers/reportes/` (`Reportes::`), `PanelController` | `app/views/reportes/`, `app/views/panel/` | `CierreSesion::Reporte`, `VentaDiaria::Reporte`, `NotaCreditoDiaria::Reporte` | Excel (`caxlsx_rails`) y PDF (`prawn`); exportaciones al SAR: archivo de texto del Art. 53, aviso de documentos no usados (Art. 42) y resumen de ventas (Art. 38) |
| ui | — | — | `app/views/layouts/` (solo lo visual), `app/views/errores/`, vistas de `sessions/`, `passwords/`, `seleccion_empresa/`, `sin_acceso/` | — | `app/components/`, `app/assets/tailwind/application.css`, `test/components/`, ilustraciones, páginas estáticas de error `public/*.html` (400, 404, 406, 422, 500) |

Cada frente además es dueño de: `app/views/navegacion/_<frente>.html.erb` (su parte del menú),
`config/locales/<frente>.es.yml`, sus pruebas en `test/{models,integration,system,controllers,policies}/<frente>/`
y, si las necesita, sus ayudantes de prueba en `test/support/<frente>/*.rb` (se cargan solos) y sus ayudantes de
vista en `app/helpers/<frente>/` (`<Modulo>::NombreHelper`, p. ej. `Inventario::InventarioHelper`). Rails incluye
todos los helpers en todas las vistas (`include_all_helpers`): los métodos de un helper de frente llevan nombres
propios del frente para no pisar los de otro.

**De la fundación** (orquestador): `Gemfile`, `config/` (menos lo de arriba), `config/routes.rb`, `config/routes/auth.rb`,
`db/`, `app/models/*.rb`, `app/lib/`, `app/policies/{application_policy,permisos,navegacion_policy}.rb`,
`app/controllers/application_controller.rb`, `app/controllers/concerns/`, los controladores de autenticación,
`EnConstruccionController`, `app/helpers/{dinero,navegacion}_helper.rb`, `test/test_helper.rb`, `test/support/*.rb`,
`test/fixtures/`, `test/criterios.yml` (estructura), `lib/tasks/qa.rake`, `lib/qa/`, `bin/qa`, `.github/`.

Regla por defecto para lo que no está en la tabla: el código de un frente vive bajo su carpeta o su espacio de nombres:
`app/controllers/<modulo>/`, `app/views/<modulo>/`, `app/javascript/controllers/<frente>/` (Stimulus
`<frente>--nombre`), `app/jobs/<frente>/`, `app/policies/<frente>/` (políticas sin modelo, p. ej.
`authorize [:reportes, :cierre]`), `app/components/<frente>/` (componentes propios) y servicios en
`app/models/<modulo>/` (p. ej. `app/models/inventario/traslado.rb` → `Inventario::Traslado`). `app/lib/` es solo
de la fundación aunque comparta los espacios de nombres `Inventario::` y `Reportes::`. Las políticas de un modelo
(`<Modelo>Policy` en `app/policies/`) son del frente dueño del concern de ese modelo. Si algo no encaja, se pregunta.

## Rutas

`config/routes.rb` solo hace `draw(:auth)`, `draw(:plataforma)`, `draw(:fiscal)`, `draw(:pos)`, `draw(:caja)`,
`draw(:inventario)`, `draw(:admin)`, `draw(:reportes)` y `root "panel#show"`.
Cada `config/routes/<frente>.rb` trae una ruta de relleno a "En construcción":

```ruby
scope "pos", module: "pos", as: "pos" do
  get "/", to: "/en_construccion#show", defaults: { frente: "pos" }, as: :root
end
```

El frente la reemplaza por las suyas **dentro del mismo `scope`** y conserva el nombre `<frente>_root`
(lo usan el menú y EmpresaActiva: `plataforma_root_path`).

## Modelos y esquema

- Todos los modelos de negocio tienen `acts_as_tenant :empresa` y su propio `empresa_id`.
  **No son tenant:** `Empresa`, `Usuario`, `Membresia`, `SesionUsuario`, y los datos de la plataforma: `Suscripcion`,
  `PagoSuscripcion` (montos en centavos de USD), `PagoImplementacion` (abonos a `suscripciones.implementacion_centavos`, en
  centavos de lempiras) y `AccesoSoporte` (bitácora de "entrar como soporte"). `usuarios.ultimo_acceso_at`
  es el último request con sesión (se escribe como máximo cada 5 minutos).
- `ActsAsTenant.configure { require_tenant = true }`: consultar un modelo de negocio sin empresa fijada lanza
  `ActsAsTenant::Errors::NoTenantSet`. Sin tenant a propósito (plataforma, jobs, seeds):
  `ActsAsTenant.without_tenant { ... }`; una empresa: `ActsAsTenant.with_tenant(empresa) { ... }`.
  Cuidado: `membresia.tienda` es un modelo tenant; sin empresa fijada no se puede cargar.
- **Salidas del tenant** (acts_as_tenant no las bloquea: ven otras empresas aun con tenant fijado): `.unscoped`,
  `rewhere(empresa_id ...)`, `unscope(where: :empresa_id)` / `unscope(:where)` y `ActsAsTenant.without_tenant`.
  En `app/` cada uso lleva al final de **la misma línea** `# sin_tenant: <motivo>`; `bin/rails qa:tenant` (paso de
  `bin/qa`) falla si alguno no lo trae. Para una empresa, `ActsAsTenant.with_tenant(empresa)` (no es salida).
- Enums de texto con los valores de los CHECK (API congelada):
  - `Membresia#rol`: `admin supervisor cajero bodeguero` (`membresia.cajero?`, `Membresia.roles`)
  - `CaiRango`, `SerieDocumento`, `Factura#tipo_documento`: `factura: "01"`, `nota_credito: "06"`, `nota_debito: "07"`
    (`factura.nota_credito?`, `CaiRango.factura`, `CaiRango::TIPOS_DOCUMENTO`)
  - `Factura#estado`: `emitida anulada`
  - `Tienda#plan` (prefijo `plan_`): `basico pro total`
  - `Producto#tipo_isv` y `FacturaItem#tipo_isv` (prefijo `isv_`): `g15 g18 exento` (+ `exonerado` en items).
    `producto.tratamiento_isv` → `:gravado_15 | :gravado_18 | :exento` de invoicehn
  - `MovimientoInventario#tipo` (prefijo `tipo_`): `compra venta ajuste traslado_salida traslado_entrada devolucion anulacion`
  - `MovimientoCaja#tipo` (prefijo `tipo_`): `entrada salida`
  - `Pago#forma` (prefijo `forma_`): `efectivo tarjeta transferencia credito`
  - `Cliente#tipo` (prefijo `tipo_`): `contribuyente exonerado`
- Scopes y métodos: `SesionCaja.abierta`, `caja.sesion_abierta`, `CaiRango.vigentes(en: Date.current)`,
  `cai_rango.disponibles(ultimo_numero)`, `cai_rango.por_vencer?(ultimo_numero)` (< 30 días o < 500),
  `caja.identificador(:nota_credito)` → `"000-001-06"`, `empresa.emisor(tienda:)` → `Invoicehn::Issuer`,
  `usuario.membresias_vigentes` (activas, de empresa activa y, si tienen tienda, con la tienda activa),
  `Current.tiendas_permitidas`.
- `Usuario`: contraseña de al menos 8 caracteres (`Usuario::CLAVE_MINIMA`); desactivarlo borra sus `SesionUsuario`.
- Vistas de solo lectura: `CierreSesion` (`v_cierre_sesion`), `VentaDiaria` (`v_ventas_diarias`), `NotaCreditoDiaria`
  (`v_notas_credito_diarias`). Las sumas por forma de pago cuentan solo facturas 01 emitidas.
  `v_cierre_sesion` trae dos cifras de efectivo esperado, las dos calculadas en SQL (`pick`, `sum` y el lector
  de Ruby dan lo mismo; no hay `efectivo_esperado_centavos` en la vista):
  - `efectivo_esperado_calculado_centavos` = fondo + efectivo − devoluciones_efectivo + neto_movimientos, en vivo.
  - `efectivo_esperado_guardado_centavos` = `sesiones_caja.efectivo_esperado_centavos`, lo que se guardó al cerrar
    (nil mientras el turno está abierto). Junto con `efectivo_contado_centavos` y `diferencia_centavos` (guardados).
  - Desde el 22 de diciembre de 2026 `efectivo`, `tarjeta` y `transferencia` suman también los recibos sin CAI cobrados
    en el turno (no anulados), y no cuentan el pago de una factura que salió de un recibo (ese dinero ya está en el turno
    del recibo). Columnas nuevas al final: `recibos` (cantidad) y `recibos_centavos`.

Convenciones del esquema que los frentes deben respetar:

- `empresas.formato_etiqueta` (`qr` | `code128`, por defecto `qr`) y `empresas.tamano_etiqueta` (`50x25` | `100x50`)
  dicen cómo se imprimen las etiquetas de productos (`Empresa#etiqueta_qr?`, `#etiqueta_code128?`). El QR usa la gem
  `rqrcode`; el Code 128 es código propio. El permiso es `imprimir_etiquetas`.

- `pagos.monto_centavos` = lo aplicado al documento, **siempre > 0**. En una nota de crédito (06) es lo devuelto
  al cliente (una fila de `pagos` sobre la NC). `efectivo_recibido_centavos` y `vuelto_centavos` solo en efectivo,
  los dos o ninguno, y recibido = monto + vuelto.
- Notas de crédito (06): totales, subtotales e items se guardan **positivos** (igual que en la factura); el signo
  lo pone el reporte (`v_notas_credito_diarias` se resta de las ventas; `devoluciones_efectivo` del efectivo).
- **Una factura (01/06/07) es inmutable** (`app/models/factura.rb`): `destroy`/`delete` fallan (y no arrastran
  items ni pagos); ya guardada solo acepta la anulación: `estado` emitida → anulada con `anulada_at` y
  `motivo_anulacion` (una anulada ya no cambia). Por eso fiscal **inserta la factura completa** (totales, cliente,
  `documento`) en el `create!`; items y pagos se agregan después sin tocar la factura. `tienda_id` debe ser la tienda
  de la caja de la sesión (`sesion_caja.caja.tienda_id`).
- `facturas.documento` = `Invoicehn::Invoice#to_h` tal cual (JSON). Es lo que el store de invoicehn devuelve en
  `find` (`find(c).to_h == lo guardado`). El store lo reconstruye con `Invoicehn::Invoice.from_h`, **con
  `prices_include_isv: true`** cuando aplica (ver la gem).
- `factura_items.producto_id` es opcional solo para líneas sin producto del catálogo (las del contrato de invoicehn).
  La venta siempre lo llena.
- `facturas.factura_referencia_id` es NULL si la nota referencia un documento fuera del sistema (queda en `documento`).
- `facturas.sesion_caja_id`, `usuario_id` y `tienda_id` son obligatorios: el store de invoicehn se construye con
  ese contexto (en la prueba de contrato, con `sesiones_caja(:abierta)`).
- `cajas.bodega_id`: la bodega de la que la venta descuenta stock. Siempre una bodega activa: la administración de
  cajas solo ofrece y acepta bodegas activas de la tienda, tenga o no el módulo inventario (`Caja::Administracion`,
  contexto `:administracion`), e inventario no desactiva una bodega que usa una caja activa. Si la bodega guardada
  quedó inactiva (datos anteriores, p. ej. una tienda que bajó de Pro a Básico), la edición de la caja lo avisa y
  deja reactivarla sin el módulo (`PATCH /admin/cajas/:id/reactivar_bodega`, `gestionar_cajas`).
- `pagos.token_cobro` (texto, opcional): token de la pantalla de venta (16 a 64 de `A-Z a-z 0-9 - _`,
  `Pago::FORMATO_TOKEN_COBRO`; vacío → nil). Único por empresa: índice parcial
  `idx_pagos_token_cobro (empresa_id, token_cobro) WHERE token_cobro IS NOT NULL`. Ver "Idempotencia del cobro".
- `series_documento.ultimo_numero`: mientras una caja y tipo tenga un solo CAI y ningún documento de ese tipo, la
  administración deja la serie en `rango_inicial - 1` (puede ser 0) al registrar ese CAI y también al corregirlo
  (501..1000 → 1..1000 vuelve la serie a 0): la primera factura es la del inicio del rango. Es un UPDATE condicionado
  al valor leído y a que no haya documentos. Una serie con documentos de ese tipo no se mueve.
- Anular una factura devuelve stock con un movimiento `anulacion` (+); anular una nota de crédito, `anulacion` (−).

## Costuras entre frentes (quién llama a quién)

Decididas por el orquestador; ningún frente las cambia por su cuenta.

**fiscal → pos (venta).** fiscal entrega, en `app/models/facturacion/`:

```ruby
Facturacion::Emision.new(sesion_caja:, usuario:).emitir!(
  tipo: :factura,                       # :factura | :nota_credito
  lineas: [ { producto:, cantidad_milesimas:, precio_unit_centavos:, descuento_centavos: 0 } ],
  cliente: nil,                         # Cliente o nil (CONSUMIDOR FINAL)
  cliente_identidad: nil,               # obligatorio si el total pasa de L 10,000 sin RTN
  referencia: nil,                      # la Factura original en una nota de crédito
  motivo: nil
) # => Factura (01/06) ya guardada con items y `documento`; lanza Facturacion::Error con mensaje para el usuario
```

- **Claves de cada línea.** Obligatorias: `producto:` (de la empresa de la sesión) y `cantidad_milesimas:` (Integer).
  Opcionales: `precio_unit_centavos:` (por omisión el del producto; en una nota, el facturado), `descuento_centavos:`
  (por omisión 0; en una nota, la parte proporcional del descuento facturado), `descripcion:` (por omisión el nombre
  del producto), `tipo_isv:` (`"g15" | "g18" | "exento" | "exonerado"`; por omisión la tarifa del producto) y
  `costo_unit_centavos:` (por omisión el costo promedio del producto). Las tres últimas las usa la nota de crédito
  para acreditar lo que se facturó, no lo que hoy dice el catálogo. Dinero y cantidades siempre Integer (un Float →
  `ArgumentError`).
- **`cliente_identidad`**: el número de identidad (String) o un Hash `{ nombre:, numero:, tipo: "DNI" }` (`tipo` por
  omisión `"DNI"` si hay número; el DNI son 13 dígitos, con o sin guiones, y se guarda sin ellos). Sobre L 10,000 a
  consumidor final el SAR pide nombre **y** número: el nombre sale del Hash o del `cliente` sin RTN (un String solo
  no basta). pos manda `{ nombre:, numero: }` (sin `tipo`).
- **Quién puede emitir** (respaldo de Pundit para quien llama directo): usuario activo, con membresía activa en la
  empresa de la sesión y permiso `vender` (`emitir_notas_credito` en una nota de crédito), y solo en **su propia**
  sesión de caja, salvo los roles con `operar_cajas_tienda` (admin y supervisor), que emiten en cualquier caja de su
  tienda. Si no, `Facturacion::Error`.

- `emitir!` **no abre su propia transacción de nivel superior**: corre dentro de la del llamador
  (`Factura.transaction(requires_new: true)` para la serie) y usa los adaptadores
  `Facturacion::InvoicehnStore/Sequence/Ledger` con `prices_include_isv: true`.
- El **Ledger** de invoicehn no escribe nada: la tabla `facturas` es el libro.
- La fecha fiscal de invoicehn (`Invoicehn.today`: emisión, vigencia del CAI, anulación) es la de Honduras:
  `config/initializers/invoicehn.rb` la apunta a `Date.current` (`config.time_zone`), no a la zona del proceso.
- Errores que la caja debe mostrar: CAI vencido o agotado (sin rango vigente), sin sesión abierta,
  identidad faltante sobre L 10,000, nota de crédito a consumidor final sin RTN (bloqueada), modo de precio distinto.
- Mientras fiscal no se integra, pos programa contra esta firma y la prueba con un doble.

**pos (venta) → kardex y pagos.** `Ventas::Cobrar` (pos) abre la transacción, llama a `Facturacion::Emision#emitir!`,
crea los `pagos` (efectivo con recibido y vuelto) y llama a `Inventario::Kardex.registrar!(tipo: :venta, ...)` por
línea con la bodega de la caja (`caja.bodega`). Todo o nada. Una caja con la bodega inactiva no cobra
(`Ventas::Error` antes de emitir).

**Límite de descuento (`Ventas::Cobrar#cobrar!(autorizador: nil, pin: nil)`).** Con `empresas.descuento_libre_pct`
puesto, antes de abrir la transacción `Ventas::Cobrar` revisa cada línea con `Ventas::LimiteDescuento`: si alguna pasa
del límite libre, autoriza quien cobra si es admin o supervisor de la tienda; si no, `autorizador:` (Usuario) y su
`pin:` (Usuario::PinAutorizacion, el intento fallido queda guardado aunque el cobro se rechace). Sin autorización,
`Ventas::DescuentoRequiereAutorizacion` (subclase de `Ventas::Error`, con `lineas`). Nunca deja menos de L 1.00 por
unidad (`Ventas::Error`). La autorización queda en `AutorizacionDescuento` (tenant, una por factura) en la misma
transacción. Los argumentos nuevos son opcionales: quien llama sin ellos cobra igual que antes.

**Idempotencia del cobro (`pagos.token_cobro`).** La pantalla de venta lleva un token por carga
(`SecureRandom.urlsafe_base64(24)`, campo oculto `token_cobro`; uno nuevo también tras un rechazo) y
`Ventas::Cobrar#cobrar!(token_cobro:)` lo guarda en el pago de la venta. Dentro de la transacción, si ya hay un pago
con ese token en la empresa: si es de esta sesión de caja y este usuario y es la misma venta (líneas, adquirente,
forma de pago y recibido o referencia), devuelve esa factura (`repetida?`) sin emitir otra; si no, `Ventas::Error`
("Esta pantalla ya cobró la venta …"). Si dos envíos llegaran a insertar a la vez, el índice único rechaza el
segundo (`ActiveRecord::RecordNotUnique`) y se devuelve la factura del primero. Con token no se mira `serie_vista`
(dos pestañas de la misma caja cobran ventas distintas aunque el carrito sea igual); sin token (una pantalla cargada
antes de este cambio) sigue la guardia anterior por `serie_vista`.

**fiscal (anulación y nota de crédito) → kardex y pagos.** `Facturacion::Anulacion` registra `anulacion` (+) por línea
con producto. Si la factura salió de un recibo sin CAI, no mueve kardex: el recibo vuelve a `pendiente`
(`Recibo#volver_a_pendiente!`). La nota de crédito (pantalla de fiscal) registra `devolucion` (+) y crea el `pago` de lo devuelto.

**caja (cuadre y cierre) → reportes.** Mientras el turno está abierto, el cuadre muestra
`CierreSesion#efectivo_esperado_calculado_centavos`. Al cerrar, caja guarda en `sesiones_caja` ese valor calculado
(`efectivo_esperado_centavos`), el contado y `diferencia_centavos` = contado − esperado, en la misma transacción.
Los reportes de diferencias (por cajero, faltantes y sobrantes) usan **lo guardado**:
`efectivo_esperado_guardado_centavos` y `diferencia_centavos`; lo que pase después del cierre (p. ej. una anulación)
cambia el calculado pero no el cuadre de ese turno.

**Rutas entre frentes (congeladas).** Además de `<frente>_root_path`:
- fiscal: `fiscal_imprimir_factura_path(factura)` → `GET /fiscal/facturas/:id/imprimir` (factura o nota de crédito en 80 mm,
  layout `print`, abre el diálogo de impresión). pos redirige ahí después de cobrar.
- caja: `caja_abrir_path(caja)` → `GET /caja/cajas/:caja_id/abrir` (formulario de apertura). pos manda ahí si la caja no
  tiene sesión abierta. Y `caja_cierre_path(sesion_caja)` → `GET /caja/sesiones/:id/cierre`.
- pos: `pos_venta_path(caja)` → `GET /pos/cajas/:caja_id` (pantalla de venta de esa caja). caja redirige ahí al abrir.

**Store de invoicehn y la factura inmutable.** El store usa `Factura#revertir_emision!` en `delete_document` (solo
lo llama invoicehn para deshacer una emisión incompleta, y su contrato de pruebas). `save_document` de la forma
anulada actualiza `estado`, `anulada_at`, `motivo_anulacion` y `documento` (lo único que el modelo deja cambiar).

**Tienda en la caja.** `Current.tienda` es `nil` cuando la membresía cubre todas las tiendas. pos y caja toman la tienda
de `caja.tienda`, y validan que la caja esté en `Current.tiendas_permitidas`.

**Datos para pruebas de otros frentes.** `crear_documento!` (`test/support/documentos_helper.rb`, fundación) crea
facturas y notas de crédito completas (items, pagos, `documento`) sin el código de fiscal. caja, reportes y los demás
frentes lo usan en sus pruebas.

## Núcleos compartidos (`app/lib/`)

### `Inventario::Kardex.registrar!`

```ruby
resultado = Inventario::Kardex.registrar!(
  bodega:, producto:, tipo: :venta, cantidad_milesimas: -1500,
  costo_unit_centavos: nil,      # nil = costo promedio actual
  referencia: "000-001-01-00000042", usuario: Current.usuario,
  proveedor: nil, nota: nil)
resultado.movimiento       # MovimientoInventario
resultado.existencia       # Existencia ya actualizada
resultado.stock_negativo?  # true => la UI avisa (vender sin stock se permite)
```

- Único punto de escritura de `movimientos_inventario` y `existencias` (existencias = suma del kardex por bodega).
- Signo lo da quien llama: `compra traslado_entrada devolucion` > 0; `venta traslado_salida` < 0;
  `ajuste anulacion` ≠ 0. Si no, `ActiveRecord::RecordInvalid` (y el CHECK de la base lo respalda).
- `compra` recalcula `productos.costo_centavos` (promedio ponderado por producto en toda la empresa; si el stock
  previo es ≤ 0 toma el costo de la compra; redondeo medio hacia arriba).
- Bodega y producto de otra empresa (o de otra que el tenant) → `ArgumentError`. Necesita tenant fijado.
- Bodega inactiva → `Inventario::Kardex::BodegaInactiva` (subclase de `ArgumentError`; `error.bodega`) con un mensaje
  en español para el usuario ("La bodega X está inactiva: …"), para cualquier tipo de movimiento. Quien llama lo
  muestra: pos lo evita antes de emitir (`Ventas::Error`), fiscal lo convierte en `Facturacion::Error` (anulación y
  nota de crédito) e `Inventario::Formulario` lo deja en `errors` (rescata `ArgumentError`).
- Dentro de la transacción de la venta corre en un savepoint propio (`transaction(requires_new: true)`): si falla,
  movimiento y existencia se deshacen juntos aunque el llamador rescate el error; si la venta se deshace, el kardex
  también. El kardex no se edita (`readonly?`).
- Un traslado son dos llamadas (`traslado_salida` en origen, `traslado_entrada` en destino) en una transacción.

### `Cantidad` (milésimas)

`Cantidad.parse("1.5") → 1500`, `parse("1,234.25") → 1234250`, `parse("-2") → -2000`, `parse(".5") → 500`,
`parse("") → nil`; `Float` → `TypeError`. Gramática del texto (sin espacios a los lados):
`-?` + enteros + `.ddd` opcional (1 a 3 decimales), con al menos un dígito. Los enteros van sin comas (`1234`) o
con comas de miles **bien puestas** (`1,234,567`: primer grupo de 1 a 3 dígitos sin cero inicial y grupos de 3).
Todo lo demás → `ArgumentError` con un mensaje en español para mostrar al usuario: `"1,5"`, `"12,34"`, `"1,2,3"`
(la coma no es decimal: use punto), `"1 5"` (espacios dentro), `"1.2345"` (más de 3 decimales), `"+1"`, `"abc"`.
`Cantidad.formatear(1500) → "1.5"`, `formatear(1500, unidad: "LB") → "1.5 LB"`; solo `Integer` (otro tipo →
`TypeError`, como `Dinero`).
`Cantidad.a_rational(1500) → (3/2)` para `Invoicehn::LineItem quantity:`.

### Dinero

`Dinero.lempiras(8550) → "L 85.50"`, `lempiras(-1200) → "-L 12.00"`, `lempiras(nil) → "—"`; solo `Integer`.
En vistas: helper `lempiras(centavos)` y `cantidad(milesimas, unidad:)` (`DineroHelper`), o `MoneyComponent`.

`Dinero.parse(texto, maximo: Dinero::MAXIMO_CENTAVOS)` lee lempiras escritos → centavos `Integer` (sin Float):
`parse("1,234.50") → 123450`, `parse("L 85.5") → 8550` (`L`, `L.` o `l` al inicio, opcional), `parse(".50") → 50`,
`parse("12.300") → 1230` (decimales de más solo si son ceros), `parse("")`/`parse(nil)`/`parse("L") → nil`.
Gramática de `Cantidad` (comas de miles bien puestas, punto decimal), con **máximo 2 decimales**, sin negativos y con
tope `MAXIMO_CENTAVOS` = L 1,000,000,000.00 (`maximo: nil` lo quita, para quien aplica un tope propio más bajo).
Lo demás → `Dinero::Error` (subclase de `ArgumentError`) con mensaje en español y `motivo`
(`:formato | :negativo | :decimales | :maximo`): `"1,5"`, `"1.234"`, `"-5"`, `"abc"`, `"1,000,000,000.01"`. Solo texto:
un `Float` o un `Integer` → `TypeError` (un Integer sería ambiguo: ¿lempiras o centavos?). `Pos::Monto` e
`Inventario::Montos` leen con él y conservan sus mensajes; `Cajas::Monto` tiene su propio tope (L 99,999,999.99).

### `Reportes::Periodo`

`Reportes::Periodo.dia(fecha)`, `.semana(fecha)` (lunes a domingo), `.mes(fecha)` → `Range` de `Time` UTC con fin
**exclusivo**, en hora de Honduras: `Factura.where(created_at: Reportes::Periodo.semana(fecha))`.
`Reportes::Periodo.fechas(rango)` → `Date..Date` para consultar las vistas por `fecha`. Sin fecha: hoy en Honduras.
Un `Date` (o `String`) es la fecha de Honduras tal cual; un instante (`Time`, `DateTime`, `TimeWithZone`) se pasa
primero a hora de Honduras: `dia(Time.utc(2026, 12, 6, 3))` es el 5 de diciembre.

### `Current`

`Current.usuario`, `.sesion_usuario`, `.membresia`, `.empresa` (= tenant), `.tienda` (nil = todas las tiendas
de la empresa), `.rol`, `.tiendas_permitidas`. Lo llena `EmpresaActiva`; no se asigna en los frentes.

### Pundit y `Permisos`

- `pundit_user` = `Current.membresia` (nil fuera de una empresa). `ApplicationPolicy` niega todo por defecto y da
  `permite?(:accion)`, `rol`, `usuario`, `plataforma?` y `tienda_permitida?(tienda_id)`.
- `Permisos.permite?(rol, :accion)` es la matriz de `docs/DECISIONES.md` como datos (`app/policies/permisos.rb`).
  Una acción desconocida lanza `KeyError`. Acciones: `ver_panel ver_productos vender operar_caja_propia
  operar_cajas_tienda registrar_movimientos_caja aprobar_diferencias_cierre ver_facturas reimprimir_facturas_propias
  anular_facturas emitir_notas_credito exportar_sar ver_inventario gestionar_productos registrar_compras
  ajustar_inventario trasladar_inventario ver_kardex ver_reportes ver_ventas gestionar_usuarios gestionar_cai
  gestionar_tiendas gestionar_cajas gestionar_bodegas configurar_empresa` y las del módulo de contabilidad
  (`ver_contabilidad registrar_partidas cerrar_periodos reabrir_periodos configurar_contabilidad
  registrar_documentos_proveedor registrar_pagos_proveedor gestionar_bancos registrar_abonos_cliente`) y `ver_utilidad`
  (admin y contador: costo, utilidad y margen del reporte administrativo). Una acción nueva se pide a la fundación.
- `ver_panel` lo tienen todos los roles, pero **toda cifra de ventas** (panel incluido: ventas del día, totales,
  gráficas) la pinta el frente reportes solo con `permite?(:ver_ventas)` (admin y supervisor). Cajero y bodeguero
  ven el panel sin ventas.
- `reimprimir_facturas_propias` (admin, supervisor, cajero): el frente fiscal la limita a las facturas de las
  sesiones de caja del propio usuario (`factura.sesion_caja.usuario_id == usuario.id`); ver todas es `ver_facturas`.
- `after_action :verify_authorized` en todo controlador. Toda acción llama `authorize` (o `policy_scope` +
  `skip_after_action :verify_authorized` si aplica). Acceso denegado → 403 con `errores/acceso_denegado`.
- `NavegacionPolicy`: `panel? pos? caja? inventario? fiscal? reportes? admin? plataforma?` decide qué parciales del
  menú se ven y protege las páginas de relleno.
- Módulos por tienda: `modulo?(:inventario | :reportes)` en `ApplicationPolicy` (alguna tienda de la membresía lo tiene;
  `Membresia#tiendas_con_modulo` da los ids). Lo que es de un módulo lo pide en su política además del permiso.
- Módulo por empresa: `contabilidad?` (activo o pausado: se ve) y `contabilidad_activa?` (además se registra) en
  `ApplicationPolicy`, de `Empresa::Contabilidad` (`empresas.contabilidad_desde`, `contabilidad_pausada_at`).
- Formatos: un controlador responde solo HTML; una extensión que no sirve (`.json`) da 406 antes de la acción.
  Para exportar: `permitir_formatos :xlsx, :pdf, :text` (Reportes::BaseController).
- Booleanos NOT NULL: `valida_booleano :activa` en el modelo (un campo en blanco vuelve con 422, no 500).

### `EmpresaActiva` (concern de `ApplicationController`)

En cada request: usuario activo (si no, al login), membresía activa en la empresa de la sesión, empresa activa y,
si la membresía está limitada a una tienda, esa tienda activa (si no, borra la empresa de la sesión y manda a
escoger empresa, a la consola plataforma o a "sin acceso"; una tienda que no se puede cargar niega el acceso, nunca
abre todas las tiendas);
llena `Current` y llama `set_current_tenant(Current.empresa)`.
Controladores sin empresa: `permitir_sin_empresa` (mismas opciones que `skip_before_action`). La consola
plataforma lo usa y autoriza con `plataforma?`; consulta con `ActsAsTenant.without_tenant`.

## UI

- Tokens de Tailwind (`app/assets/tailwind/application.css`): `fondo superficie borde texto tenue primario
  primario-oscuro primario-suave acento acento-suave exito exito-suave aviso aviso-suave error error-suave`,
  `font-display` (Space Grotesk), `animate-entra animate-linea animate-pulso animate-anillo`; clases `tarjeta`,
  `tarjeta-viva`, `boton-primario`, `boton-secundario`, `campo`, `etiqueta`, `cifra`, `fondo-puntos`.
  Escriba las clases completas (Tailwind no ve clases armadas con interpolación).
  Contraste (`docs/DECISIONES.md`): `text-acento` y `text-exito` solo para texto grande o íconos; el texto pequeño
  usa `text-cyan-800` / `text-emerald-700` (y `text-red-700` sobre fondos suaves de error).
- Layouts: `application` (menú lateral + barra con la empresa activa), `sesion` (login y escoger empresa),
  `print` (80 mm, negro sobre blanco, `@page { size: 80mm auto }`). Movimiento solo con CSS, corto, y respeta
  `prefers-reduced-motion`.
- Menú: el layout pinta `app/views/navegacion/_<frente>.html.erb` si `NavegacionPolicy#<frente>?` lo permite.
  Dentro, `enlace_navegacion "Texto", ruta, icono: :caja` (íconos en `NavegacionHelper::ICONOS`).
- Componentes (`app/components/`, interfaz congelada; ver el comentario de cada uno):
  `BadgeComponent.new(tono:, punto:)`, `KpiCardComponent.new(titulo:, valor:, detalle:, tono:)`,
  `MoneyComponent.new(centavos:, signo:)`, `TablaComponent.new(filas:, vacio:, id:, ilustracion: :carpetas)` con `t.columna("Título",
  alinear: :derecha) { |fila| ... }`, `ModalComponent.new(id:, titulo:)` con `with_pie` y
  `ModalComponent.disparador(id)`, `EstadoVacioComponent.new(titulo:, descripcion:)` con `with_accion`,
  `FlashComponent.new(flash:)`, `PageHeaderComponent.new(titulo:, subtitulo:)` con `with_acciones`.
  Tonos: `neutro primario acento exito aviso error`.
- Flowbite: solo markup + JS (`import "flowbite"`, bundle de Turbo). ApexCharts: `import ApexCharts from "apexcharts"`.

## Pruebas

- `test/test_helper.rb` carga `test/support/**/*.rb`. Fixtures compartidas (no se editan): empresas `principal` y
  `secundaria`; usuarios `plataforma admin supervisor cajero bodeguero dueno cajero_segunda membresia_inactiva
  desactivado sin_membresia` (contraseña `SesionHelper::CLAVE`); `dueno` es admin en `principal` y cajero en
  `secundaria`; tiendas `centro` ("000") `norte` ("001") `segunda`; cajas `caja1` ("001") `caja2` `caja_norte`
  `caja_segunda`; bodegas `centro norte segunda`; productos `arroz` (g15) `cerveza` (g18) `frijol` (exento, LB)
  `clavos` (secundaria); CAI `caja1_factura` y `caja1_nota_credito` (vigentes; identificador `000-001-01/06`),
  `caja2_factura` (por vencer), `caja_norte_vencido`, `caja_segunda_factura`; serie `caja1_factura`;
  sesiones de caja abiertas `abierta` (caja1, cajero) y `segunda_abierta`. Las demás tablas arrancan vacías:
  cada prueba crea lo que necesita.
- Ayudantes:
  - `con_tenant(empresa) { ... }` / `sin_tenant { ... }` — nunca hay tenant fijo para todo el proceso.
    Los accesos a fixtures (`productos(:arroz)`) funcionan sin tenant.
  - `assert_aislado(Modelo, propia:, ajena:)` — consultas y `find` no ven registros de la otra empresa.
  - `assert_respuesta_aislada(*textos_de_la_otra_empresa)` — en integración y sistema. Exige una respuesta 2xx en
    integración (en sistema, no estar en el login) y busca cada texto tal cual, escapado por ERB y en el texto
    visible.
  - `iniciar_sesion(usuario, empresa: nil)` y `cerrar_sesion` — en integración y sistema. `iniciar_sesion` falla
    ("No se pudo iniciar sesión como ...") si el login se rechaza.
  - `assert_aislado` sirve también con las vistas sin llave primaria (`VentaDiaria`, `NotaCreditoDiaria`): compara
    por `empresa_id`.
  - `solo_qa_final! :concurrencia | :rendimiento | :respaldo` — la prueba corre solo con `bin/qa --final`.
    CI corre `bin/qa --final` con `QA_SIN_RENDIMIENTO=1`: concurrencia y respaldo corren en cada PR; rendimiento
    (tiempos) solo en local.
- System tests: `ApplicationSystemTestCase` (Chrome headless, 1400×1000, con el arreglo de Chrome 158 y la consola
  del navegador disponible en `page.driver.browser.logs.get(:browser)`). El `setup` vacía la consola (cada prueba ve
  solo lo suyo; `consola_del_navegador` lee y vacía, `errores_de_consola_del_navegador` da los SEVERE) y
  `Capybara.enable_aria_label = true` (`fill_in`, `click_on`... encuentran también por `aria-label`).
- `bin/qa` = `bin/ci`: rubocop, bundler-audit, importmap audit, brakeman, zeitwerk, pruebas, system tests, seeds,
  `qa:criterios` y `qa:tenant`. CI de GitHub corre `bin/qa --final` (sin las de rendimiento).
- `qa:criterios` (`Qa::Criterios`): cada fila del plan una sola vez en `test/criterios.yml`; un criterio `cumplido`
  apunta a un archivo `test/..._test.rb` que existe y, si tiene `etiqueta`, ese archivo llama
  `solo_qa_final! :<etiqueta>`.

## Datos de demostración

`bin/rails db:seed` (idempotente) imprime los usuarios demo; `bin/rails runner db/seeds/rendimiento.rb` carga 5,000
productos con `insert_all`. Los seeds son de la fundación. En producción `db:seed` no carga los datos demo
(usuarios con contraseña conocida) salvo con `SEED_DEMO=1` a propósito.

## Llantera, cliente 2 (diciembre 2026): proveedores, conteos y caja chica

La fundación ya trae el esquema (migración `20261208000020`), los modelos `Proveedor`, `ConteoInventario`, `ConteoLinea`,
`CajaChica`, `MovimientoCajaChica`, `Producto#medida` y `#condicion`, `Compra#proveedor_registrado` (`compras.proveedor_id`),
`Empresa#clave_costo` y `#costo_en_clave`, y los permisos `gestionar_proveedores`, `contar_inventario`, `aplicar_conteo`,
`usar_caja_chica` y `administrar_caja_chica`. Todas las tablas nuevas llevan `acts_as_tenant :empresa`.

| Frente | Dueño de |
|---|---|
| proveedores | `Inventario::ProveedoresController`, `app/views/inventario/proveedores/`, `ProveedorPolicy`, el select de proveedor en compras y "Últimas compras" del producto |
| llantas | medida y condición en el formulario, filtros y búsqueda (productos, existencias, POS); la etiqueta con medida, proveedor y costo en clave; `clave_costo` en Administración › Etiquetas |
| conteos | `Inventario::ConteosController` y sus líneas, `app/views/inventario/conteos/`, `ConteoInventarioPolicy`, el modo `conteo` del Stimulus `inventario--escaner`, la tarjeta del Panel |
| reporte-tiendas | varias tiendas y la tabla tienda × día en `/reportes/cierre` |
| caja-chica | `CajaChicaController`, `app/views/caja_chica/`, `CajaChicaPolicy`, la reposición desde la caja de ventas, el aviso de turnos abiertos |
| importar-productos | `Inventario::ImportacionesController`, `app/models/inventario/importacion*.rb` (CSV de la librería estándar) |

## Consola de super admin (9 de diciembre de 2026): ingresos, suscripciones e implementaciones

Esquema en `20261209000022_plataforma_suscripciones_soporte.rb`. Todo cuelga de `Plataforma::BaseController`
(`exigir_plataforma`, `con_tenant_de_la_empresa`); las consultas de todas las empresas van en
`ActsAsTenant.without_tenant` con `# sin_tenant: <motivo>`. Las monedas no se mezclan: mensualidad en USD,
implementación en lempiras. Antes del 13 de diciembre nada se bloquea por vencimiento: solo se muestra el estado.

| Frente | Rutas | Archivos |
|---|---|---|
| plataforma-suscripciones | `config/routes/plataforma_suscripcion.rb` | `Plataforma::SuscripcionesController`, `Plataforma::PagosSuscripcionController`, `app/views/plataforma/suscripciones/`, `Suscripcion#registrar_pago!` |
| plataforma-implementacion | `config/routes/plataforma_implementacion.rb` | `Plataforma::ImplementacionesController`, `Plataforma::PagosImplementacionController`, `app/views/plataforma/implementaciones/`, `Suscripcion#registrar_abono!` |
| plataforma-panel | `config/routes/plataforma_panel.rb` y, en `config/routes/plataforma.rb`, solo la línea de `plataforma_root` y el `only:` de empresas | `Plataforma::PanelController`, `Plataforma::UsuariosController`, `Plataforma::EmpresasController` (index, show, aplicar_plan), `app/views/plataforma/panel/`, `app/views/plataforma/usuarios/`, `app/views/plataforma/empresas/index` y `show`, `app/views/plataforma/tiendas/edit`, `Authentication#resume_session` (último acceso) |

- `app/views/plataforma/empresas/_pestanas.html.erb` (locales `empresa`, `activa`) es compartido: cada frente lo pinta
  arriba de su pestaña y no lo edita.
- Del PR de esquema, para los tres frentes:
  - `Suscripcion#estado` (`prueba activa por_vencer vencida suspendida`), `Suscripcion.estado_de(suscripcion_o_nil)`
    (`:sin_control` si no hay), `#vence_el`, `#dias_para_vencer`, `#en_gracia?`;
  - `#saldo_implementacion_centavos` e `#implementacion_pagada_centavos`;
  - `dolares(centavos)` (ayudante de vista y `Dinero.dolares`): "US$ 75.95". Las lempiras siguen con `lempiras`.

## Correo (9 de diciembre de 2026): Resend, invitaciones y avisos

Esquema en `20261210000023_correo_invitaciones_avisos.rb`. La configuración (Resend en producción, `tmp/correos` en
desarrollo, reintentos en `config/initializers/correo.rb`) y el diseño (`layouts/mailer`, `CorreoHelper#boton_correo`)
son del PR base: los frentes no los editan.

| Frente | Rutas | Archivos |
|---|---|---|
| correo-invitaciones | `config/routes/invitaciones.rb` (lo agrega en `config/routes.rb` con `draw(:invitaciones)`), `post :reenviar_invitacion` en `admin/membresias` (`config/routes/admin.rb`) y en `plataforma/empresas/:id/usuarios` (`config/routes/plataforma_panel.rb`) | `InvitacionesMailer`, `InvitacionesController`, `Admin::AltaMembresia` (el correo que manda), las listas de usuarios de admin y plataforma, `PasswordsController` (extraer su validación a un concern) |
| correo-avisos | ninguna | `SuscripcionesMailer`, `PlataformaMailer`, `AvisosSuscripcionJob`, `ResumenPlataformaJob`, `config/recurring.yml` |

- Del PR base, para los dos frentes:
  - `Usuario#pendiente_de_invitacion?` (`clave_creada_at` vacío), `Usuario#clave_al_azar!` (la cuenta queda
    pendiente) y `Usuario::INVITACION_VIGENCIA` (72 horas). Cualquier otra contraseña que se guarde marca
    `clave_creada_at` sola (seeds, `plataforma:crear_usuario`, "¿Olvidó su contraseña?").
  - Token: `usuario.generate_token_for(:invitacion)` / `Usuario.find_by_token_for(:invitacion, token)`; deja de
    servir al crear la contraseña.
  - `usuarios.invitado_at` (límite de reenvío) y `suscripciones.ultimo_aviso` (clave del último aviso, p. ej.
    `"2026-12-31:7"`).
  - Cada correo nuevo lleva su vista previa en `test/mailers/previews/` y versión HTML y texto.

## Clínica dental (diciembre 2026): compras, consumo y servicios

La fundación ya trae el esquema (migración `20261206000017`, Active Storage instalado sin rutas públicas), los modelos
`Compra`, `OrdenConsumo`, `RecetaItem`, `Producto#servicio`, el tipo de kardex `consumo` (salida), el permiso
`registrar_consumo` (admin, bodeguero), `MovimientoInventarioPolicy#consumo?` y las rutas. Cada frente agrega su enlace en `app/views/navegacion/_inventario.html.erb` (compras cambia "Compras" a `inventario_compras_path`; consumo agrega "Consumo interno" con `policy(MovimientoInventario).consumo?`).
`Inventario::Kardex.registrar!` acepta `compra:` y `orden_consumo:` y rechaza un servicio (`Inventario::Kardex::SinStock`).

| Frente | Dueño de |
|---|---|
| compras | `Compra::Registro`, `Inventario::ComprasController` (index, new, create, show, foto), `app/views/inventario/compras/`, `app/models/inventario/compra*.rb`, (usa el Stimulus genérico `inventario--lineas` de la fundación), `CompraPolicy` |
| consumo | `OrdenConsumo::Registro`, `Inventario::ConsumosController`, `app/views/inventario/consumos/`, `app/models/inventario/consumo*.rb`, `OrdenConsumoPolicy` |
| servicios | `Producto::Servicio`, `RecetaItem::Receta`, `Inventario::RecetasController`, `app/views/inventario/recetas/`, el campo "servicio" del formulario de productos, y en pos/fiscal: no mover stock de servicios y registrar el `consumo` de su receta al vender (y revertirlo al anular) |

Los tres pueden tocar `config/locales/inventario.es.yml` (agregar claves, no cambiar las que hay).

### Costuras nuevas (clínica, ya integradas)
- **pos → kardex (servicios):** `Ventas::Cobrar` no registra `venta` para un servicio. Por cada fila de su receta registra
  `consumo` (−round(cantidad × receta / 1000)) con `referencia` = número de la factura y sin `orden_consumo_id`.
  El costo de la línea de factura del servicio es el costo de su receta.
- **fiscal → kardex:** `Facturacion::Anulacion` revierte esos consumos con `anulacion` (+), con la cantidad y el costo que
  se registraron. Los reconoce por la referencia de la factura y `orden_consumo_id` nulo, así que **toda orden de consumo
  manual debe llevar `orden_consumo_id`**. `Facturacion::NotaCredito` no devuelve stock de un servicio ni de sus insumos.
- **Compras y consumo:** `Compra` y `OrdenConsumo` agrupan sus movimientos (`compra_id` y `orden_consumo_id`). El kardex
  enlaza cada movimiento a su documento.

## Cotizaciones / proformas (9 de diciembre de 2026)

Esquema en `20261210000024_create_cotizaciones.rb` (`cotizaciones`, `cotizacion_items`, ambas con `acts_as_tenant :empresa`).
Frente dueño: **pos**.

- `Cotizacion` (`Cotizacion::Registro`): correlativo `COT-%06d` por empresa, estados `abierta | facturada | cancelada`
  (prefijo `estado_`), inmutable tras emitirse salvo las transiciones `facturar!(factura)` y `cancelar!`.
- No consume CAI (`series_documento`), no crea `Pago` ni `MovimientoInventario`, y no participa en `v_cierre_sesion`,
  `v_ventas_diarias` ni exportaciones del SAR.
- Costura con cobro: `Ventas::Cobrar#cobrar!` acepta `cotizacion: nil` opcional y marca `cotizacion.facturar!(factura)`
  dentro de `Factura.transaction`.
- Rutas bajo `/pos`: `POST /pos/cajas/:caja_id/cotizaciones` y `resources :cotizaciones, only: %i[index show]` con
  `get :imprimir` (80 mm, layout `print`), `show.pdf` (PDF carta) y `post :cancelar`. Permiso: `vender` (`CotizacionPolicy`).

## Recibos sin CAI (22 de diciembre de 2026)

Esquema en `20261222000026_create_recibos.rb` (`recibos`, `recibo_items`, ambas con `acts_as_tenant :empresa`).
Frente dueño: **pos**. Decisión en docs/DECISIONES.md ("Recibo sin CAI convertible a factura").

- `Ventas::EmitirRecibo#emitir!(lineas:, forma:, cliente_documento: nil, cliente_nombre: nil, efectivo_recibido_centavos: nil,
  referencia: nil, token_cobro: nil, autorizador: nil, pin: nil)` (subclase de `Ventas::Cobrar`: mismas validaciones de líneas,
  bodega y límite de descuento). Correlativo por caja (`numero`, `referencia` `R-000-001-00000001`), pago en las columnas del
  recibo, kardex `venta` / `consumo` con la referencia del recibo. No consume CAI ni crea `Pago`. El `token_cobro` es único por
  empresa en `recibos` y no puede repetirse entre un recibo y una factura.
- `Ventas::FacturarRecibo.new(recibo:, sesion_caja:, usuario:).facturar!(cliente_documento: nil, cliente_nombre: nil)`: emite la
  factura con `Facturacion::Emision` y las líneas guardadas del recibo; crea su `Pago` (excluido del cuadre) y su
  `AutorizacionDescuento` si el recibo la tenía; no mueve kardex. `recibos.factura_id` es único.
- `Recibo#anular!(usuario:, motivo:)`: pendiente, permiso `anular_recibos` (admin y supervisor); kardex `anulacion` (+).
- Rutas bajo `/pos`: `POST /pos/cajas/:caja_id/recibos` y `resources :recibos, only: %i[index show]` con `get :imprimir`,
  `post :facturar` y `post :anular`. Política `ReciboPolicy`.
- No entran en `v_ventas_diarias`, `v_notas_credito_diarias` ni en las exportaciones del SAR. `Reportes::RecibosPendientes`
  los informa en el cierre y el panel.

## Contabilidad (23 de diciembre de 2026)

Frente dueño: **contabilidad** (`app/controllers/contabilidad/`, `app/policies/contabilidad/`, `app/views/contabilidad/`,
`config/routes/contabilidad.rb`, `config/locales/contabilidad.es.yml`, `test/support/contabilidad/`). Decisión en
docs/DECISIONES.md ("Módulo de contabilidad").

- Fase 0 (esquema `20261223000027_contabilidad_activacion.rb`): `empresas.contabilidad_desde` (día 1, CHECK) y
  `contabilidad_pausada_at`; `membresias.rol` admite `contador` (`Membresia.roles_para(empresa)` lo ofrece solo con el
  módulo; un contador no se limita a una tienda); `bitacora_plataforma` (no tenant, solo agrega filas,
  `BitacoraPlataforma.registrar!`); `pagos.recibo_id` (lo pone `Ventas::FacturarRecibo`).
- Consola plataforma: `Plataforma::ContabilidadesController` en `/plataforma/empresas/:empresa_id/contabilidad`
  (`show`, `create` con `contabilidad[desde]=AAAA-MM`, `pausar`, `reanudar`), política `Plataforma::ContabilidadPolicy`.
- Menú: `contabilidad` en `NavegacionHelper::FRENTES_DEL_MENU`, `NavegacionPolicy#contabilidad?` (`ver_contabilidad` y
  el módulo). `contabilidad_root` abre el panel del módulo.
- Pruebas: `activar_contabilidad!(empresa, desde:)` y `crear_contador!(empresa)` (`test/support/contabilidad/`).
- Fase 1 (esquema `20261223000028_create_libro_mayor.rb`, con los primeros **triggers** del repositorio):
  `cuentas_contables` (árbol por código), `periodos_contables`, `partidas`, `partida_lineas`, `cuentas_enlace`,
  `categorias_gasto`, `errores_contabilizacion`. Los triggers rechazan crear una partida ya contabilizada, contabilizar
  una que no cuadra (debe <> haber, total cero, menos de dos líneas, cuenta de grupo o de otra empresa, mes cerrado o
  inexistente) y cualquier cambio o borrado de una contabilizada o de sus líneas (solo se le asigna `numero` una vez).
  `db:schema:dump` los conserva (`.schema` de sqlite3); `test/models/contabilidad/triggers_test.rb` lo comprueba.
- Interfaz para los demás frentes y las fases siguientes:
  - `Contabilidad::Asiento.contabilizar!(fecha:, concepto:, lineas: [{ cuenta:, debe:/haber:, tienda:, descripcion: }],
    tipo: "automatica", origen: nil, evento: nil, tienda: nil, sesion_caja: nil, usuario: nil)`: `cuenta` es una clave de
    `Contabilidad::CatalogoBase::ENLACES` (Symbol), un código (String) o una `CuentaContable`. Omite líneas en cero, pasa
    los negativos al otro lado, lanza `Contabilidad::Descuadre` si no cuadra y mueve al mes siguiente lo que cae en un mes
    cerrado (`fecha_origen`). Con origen + evento es idempotente (índice único `idx_partidas_origen`).
  - `Contabilidad::Reversion.revertir!(partida, motivo:, usuario:)`; `Partida#contabilizar!`.
  - `Contabilidad::Saldos`, `Contabilidad::Balanza`, `Contabilidad::Mayor`, `Contabilidad::LibroDiario` (rango de fechas y
    tienda opcional); PDF en `Contabilidad::Pdf::*` (subclases de `Reportes::Pdf::Documento`).
  - `Contabilidad::Activacion.new(empresa).ejecutar!` (catálogo de la plantilla, enlaces, categorías y meses; idempotente):
    la llama la consola plataforma al activar y al reanudar.
- Rutas bajo `/contabilidad`: `cuentas`, `enlaces`, `partidas` (`contabilizar`, `revertir`), `periodos`, `diario`, `mayor`,
  `balanza` (los libros con `.xlsx` y `.pdf`). Políticas en `app/policies/contabilidad/`.
- Fase 2 (esquema `20261223000029_contabilidad_automatica.rb`): `partidas_kardex` (movimiento del kardex → partida, valor y
  tienda; único por movimiento; `partida_id` NULL = no mueve la contabilidad; no cambian ni se borran, triggers),
  `empresas.contabilidad_barrido_at`, `periodos_contables.reabierto_at/reabierto_por_id/motivo_reapertura` e índice
  `idx_kardex_referencia` (empresa_id, referencia).
  - `Contabilidad::Barrido.run!(empresa, limite: nil)` y `#pendientes(hasta:)`; job `Contabilidad::BarridoJob`
    (`config/recurring.yml`, cada 5 minutos; con `empresa_id` lo encola `Contabilidad::Activacion`). Las fuentes son
    `Contabilidad::Fuentes::*` (una por documento: `evento`, `alcance`, `columna_fecha`, `asiento(origen)`); un frente que
    agregue un documento que mueva dinero, inventario o impuesto agrega su fuente a `Barrido::FUENTES`.
  - **Contrato con el POS:** la contabilidad encuentra el kardex de un documento por su número en
    `movimientos_inventario.referencia` (factura y nota: `numero`; recibo: `referencia`), por `compra_id`,
    `orden_consumo_id` o `CONTEO-<id>`. Lo que no es de un documento conocido se contabiliza como movimiento suelto
    (ajuste, traslado, carga). Si un frente cambia esas referencias, avisa al frente contabilidad.
  - `Contabilidad::ValorKardex` (valor de un movimiento, también en SQL), `Contabilidad::Apertura`,
    `Contabilidad::Conciliacion.new(periodo, tienda:)` (verificaciones del cuadre), `Contabilidad::CierreMes`
    (`impedimentos`, `cerrar!`, `reabrir!(motivo:)`), `Contabilidad::DiarioResumido`.
  - Rutas: `POST /contabilidad/barrido`, `/contabilidad/cuadre`, `/contabilidad/apertura`,
    `POST /contabilidad/periodos/:id/cerrar` y `reabrir`, `diario?vista=resumido` (también `.xlsx`).
  - `CajaChica`: con la contabilidad de la empresa, `fondo_centavos` no cambia en un update (ajuste o reposición).
  - Pruebas: `barrer!(empresa)`, `partida_de(origen, evento)`, `asientos(partida)`, `saldo_enlace(empresa, clave, tienda:, sesion:)`.
- Fase 3 (sin cambios de esquema): `Contabilidad::EstadoResultados`, `Contabilidad::BalanceGeneral`,
  `Contabilidad::LibroInventarios`, `Contabilidad::CierreEjercicio` (lo llama `CierreMes#cerrar!` en diciembre) y
  `Contabilidad::ReservaLegal`; `Contabilidad::Arbol` arma las filas por cuenta y `Saldos` acepta `excluir_tipos:`.
  Rutas `/contabilidad/resultados`, `/contabilidad/balance` e `/contabilidad/inventarios-y-balances` (con `.xlsx` y `.pdf`),
  con `LibroPolicy#show?`. Los borradores del cierre llevan de origen el periodo de diciembre (eventos
  `traslado_resultado` y `reserva_legal`).
- Fase 4 (esquema `20261224000030_create_bancos.rb`): `cuentas_bancarias`, `movimientos_bancarios` (no cambian ni se
  borran salvo conciliar y anular, triggers) y `conciliaciones_bancarias`. `CuentaBancaria.abrir!`, `MovimientoBancario.registrar!`
  (partida en la misma transacción, origen `MovimientoBancario`, eventos `registro`/`anulacion`), `ConciliacionBancaria.preparar`.
  Un documento que deja su propio `MovimientoCaja` (reposición de caja chica, depósito al banco...) se agrega a
  `Contabilidad::Fuentes::MovimientoDeCaja::LIGADOS` para que el barrido no lo contabilice dos veces. Rutas bajo
  `/contabilidad/bancos`; política `Contabilidad::BancoPolicy` (`gestionar_bancos`).
- Fase 5 (esquema `20261224000031_create_proveedores_contables.rb`): `documentos_proveedor`, `documento_proveedor_compras`
  (una compra, una factura vigente), `pagos_proveedor` y `declaraciones_isv` (no cambian ni se borran, triggers).
  `DocumentoProveedor.registrar!(atributos, usuario:, compras:, pago:)`, `PagoProveedor.registrar!`, `Contabilidad::BorradorIsv`,
  `Contabilidad::Antiguedad` (auxiliares por tramos). Un movimiento de caja chica que deja un pago lo excluye
  `Fuentes::MovimientoDeCajaChica`. Rutas `/contabilidad/proveedores/...`, `/contabilidad/libro-compras` (`vista=dmc`, `.xlsx`),
  `/contabilidad/isv`; política `Contabilidad::CuentasPorPagarPolicy`. El formulario de compras (frente inventario) avisa que el
  costo va sin ISV cuando la empresa tiene contabilidad.
- Fase 6 (esquema `20261224000032_create_cuentas_por_cobrar.rb`): `cuentas_por_cobrar` (una vigente por factura) y
  `abonos_cliente` (no cambian ni se borran, triggers). `Contabilidad::CuentasPorCobrar.sincronizar!(empresa)` (la corre el
  barrido), `CuentaPorCobrar.registrar_apertura!`, `AbonoCliente.registrar!`. Rutas `/contabilidad/cuentas-por-cobrar`
  (`.xlsx`) y `/contabilidad/libro-ventas` (`.xlsx`); política `Contabilidad::CuentasPorCobrarPolicy`
  (`registrar_abonos_cliente`: el supervisor ve y abona las de sus tiendas).
