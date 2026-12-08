# Plan de pruebas locales y paso a DigitalOcean

## Resumen

El sistema se construye y valida primero en local con datos reales de una tienda piloto. Solo se publica en DigitalOcean cuando cumple todos los criterios de aprobación de la Fase 1.

**Incluido en el MVP:**
- facturación con CAI del SAR
- devoluciones con Nota de Crédito (06)
- caja con apertura y cierre
- inventario y kardex por bodega
- usuarios con roles
- reportes de cierre diario, semanal y mensual

**Fuera por ahora:** modo offline, facturación electrónica y app móvil.

0. **Fase 0 — Gem `invoicehn`:** agregarle lo que la app necesita (ver "Fase 0" abajo) y publicar la versión.
1. **Fase 1 — Local:** construir, probar y aprobar en la computadora de Jorge.
2. **Fase 2 — DigitalOcean:** desplegar con Kamal, activar respaldos fuera de DigitalOcean y arrancar con el cliente piloto.

**Dominio:** `corporativo504.com`; la app vive en `app.corporativo504.com`.

**Nombre comercial:** pendiente. El código usa el nombre técnico `corporativo504`. El nombre visible vive solo en `APP_NAME` y en el logo.

## Stack decidido

Es una sola app Rails 8 monolítica y multi-tenant, con un solo archivo SQLite para todos los clientes. No usa Redis ni Node en producción.

| Capa | Elección | Nota |
|---|---|---|
| Framework | Rails 8 + Hotwire (Turbo + Stimulus) | Sin SPA |
| Base de datos | SQLite en modo WAL | Dinero en centavos `INTEGER`, nunca float |
| Multi-tenant | `acts_as_tenant`, columna `empresa_id` | Un archivo para todos los clientes |
| Autenticación | Generador de Rails 8 (`bin/rails generate authentication`) | Sin Devise. Un correo para todo el sistema; la empresa activa sale de `membresias` |
| Autorización | `pundit` | Roles por membresía: admin, supervisor, cajero, bodeguero |
| Facturación SAR | gem `invoicehn` (de Jorge) | Contenido de la factura, CAI, correlativo, ISV por tarifa, redondeo del Art. 9, total en letras. Requisitos en `docs/SAR.md` |
| Módulos por tienda | JSON en `tiendas.modulos` | Planes: Básico, Pro, Total |
| Jobs / caché / cable | Solid Queue (dentro de Puma), Solid Cache, Solid Cable | `SOLID_QUEUE_IN_PUMA=1` |
| UI | `tailwindcss-rails` + Flowbite (importmap) + `view_component` | Componentes: Badge, KpiCard, Money, Tabla, Modal, EstadoVacio |
| Ilustraciones | Flowbite Illustrations (SVG, claro y oscuro), copiadas a `app/assets/images/ilustraciones/` | Estados vacíos, 404/500, mantenimiento, login. Confirmar licencia (MIT según Flowbite) |
| Gráficas | ApexCharts (importmap) | Para el panel y los reportes |
| Excel / PDF | `caxlsx_rails` / `prawn` + `prawn-table` | Exportar cierres y PDF de factura |
| Importar CSV | gem `csv` (la de Ruby; salió de las gems por defecto en Ruby 3.4) | Importación de productos. Aprobada por Jorge el 8 de diciembre de 2026 |
| Factura de 80 mm | Vista HTML de 80 mm + `window.print()` | `@page { size: 80mm auto }`. Es una Factura (01), no un Ticket (09) |
| Respaldos | `litestream` (gem `litestream-ruby`) + job nocturno con `aws-sdk-s3` | Fuera de DigitalOcean |
| Deploy | Kamal 2 + Thruster | Fase 2 |
| Pruebas | Minitest + system tests | Obligatorias para ISV, CAI y cuadre de caja |

## Fase 0: cambios en la gem `invoicehn`

La gem es de Jorge; se trabaja en su repositorio (`~/Documents/AI/invoicehn-gem`, GitHub `JorgePadilla/invoicehn`), no en esta carpeta. La app la usa como dependencia.

1. **Precios con ISV incluido** (Art. 7 de la Ley del ISV: al consumidor final el impuesto va incluido en el precio).
   **Hecho y publicado:** `invoicehn` 0.3.0 en RubyGems (5 de diciembre de 2026, PR #3).
   `prices_include_isv: true`; las notas heredan el modo de la factura.
   Hoy la gem recibe precios sin ISV, y un producto de L 10.00 sale como L 10.01. El modo nuevo calcula por tarifa:
   - total de la tarifa = suma de los precios con ISV de sus líneas, menos descuentos
   - base = redondeo del Art. 9 de (total ÷ 1.15 o ÷ 1.18)
   - ISV = total − base
   Así el total de la factura siempre es igual a la suma de los precios de góndola. Aceptado: en ~13 % de los casos
   el ISV impreso difiere en un centavo de "tasa × base impresa".
2. **Cantidades en milésimas:** la gem rechaza `Float`. La app guarda cantidades como enteros en milésimas
   (`1500` = 1.5 lb) y se las pasa como `Rational` o `BigDecimal`.
3. **Adaptadores para la app** (viven en la app, no en la gem): `store`, `sequence` y `ledger` sobre ActiveRecord,
   uno por empresa, verificados con `Invoicehn::TestSupport::*Contract`.
   El `store` debe pasar `prices_include_isv: true` cada vez que reconstruye una factura desde la base;
   si no, los totales se recalculan con precios sin ISV.
4. **Vista de 80 mm:** la gem trae renderizadores de texto y PDF. La factura de 80 mm se arma en la app con los datos de la gem;
   si hace falta un renderizador de 80 mm se agrega a la gem.
5. **En el `Gemfile`:** `gem "invoicehn", "~> 0.3"`. Si la app necesita algo nuevo de la gem antes de publicarlo,
   se usa temporalmente `path: "../invoicehn-gem"` y se vuelve a la versión publicada antes de la Fase 2.

## Fase 1: ambiente local

En local la app corre igual que en producción: SQLite, Solid Queue dentro de Puma y los mismos módulos.

1. Crear la app en esta carpeta con `rails new . --name=corporativo504 --database=sqlite3 --css=tailwind --skip-jbuilder`. Ruby 4.0.10 y Rails 8.1.4.x.
2. Agregar las gems `acts_as_tenant`, `pundit`, `view_component`, `caxlsx_rails`, `prawn`, `prawn-table`, `litestream`, `aws-sdk-s3` e `invoicehn` (`~> 0.3`). Fijar Flowbite y ApexCharts con `bin/importmap pin`.
3. Generar la autenticación con `bin/rails generate authentication` sobre la tabla `usuarios`, que es **global**
   (correo único en todo el sistema, sin `empresa_id`). Crear `membresias` (usuario, empresa, rol, tienda opcional).
   Después del login, si el usuario tiene más de una membresía activa, escoge la empresa. La empresa activa se guarda en la sesión.
4. Crear las migraciones a partir de `db/schema_referencia_sqlite.sql`. Las tablas son:
   - empresas, tiendas, usuarios, membresias
   - cajas, bodegas
   - productos, existencias, movimientos_inventario
   - clientes, cai_rangos, series_documento
   - sesiones_caja, movimientos_caja
   - facturas, factura_items, pagos

   Las vistas `v_cierre_sesion` y `v_ventas_diarias` van en migraciones con `execute`.
5. Configurar `acts_as_tenant :empresa` en todos los modelos de negocio. En cada request, `ApplicationController`
   toma la empresa activa de la sesión, **verifica que el usuario tenga una membresía activa en ella** y fija el tenant.
   `Usuario` y `Membresia` no son tenant: la pantalla para escoger empresa lee las membresías del usuario sin tenant fijado.
6. Escribir `db/seeds.rb` con dos empresas demo. La principal tiene:
   - 2 tiendas, 3 cajas y 2 bodegas
   - 40 productos: exentos, con ISV 15 % y con ISV 18 %
   - un rango CAI vigente por caja
   - un usuario de cada uno de los 4 roles
   - un usuario dueño con membresía en las dos empresas
7. Construir las pantallas siguiendo los bosquejos, en este orden:
   1. login
   2. productos y bodegas
   3. caja: venta y factura de 80 mm
   4. cierre de caja
   5. reportes
   6. panel
8. Levantar con `bin/dev` y probar en el navegador. Probar también en una tablet en la misma red con `bin/rails s -b 0.0.0.0`.

### Reglas de negocio

**Montos e impuestos**
- Todo monto se guarda en centavos y se muestra como `L 1,234.56`.
- Las cantidades se guardan en milésimas (`INTEGER`): 1.5 lb = `1500`. Nunca float.
- Los precios incluyen ISV. El cálculo lo hace `invoicehn` en modo "precio con ISV incluido" (Fase 0):
  base e ISV **por tarifa**, no por línea, con el redondeo del Art. 9 de la Ley del ISV (medio centavo hacia arriba).
- Los descuentos reducen la base gravable y se muestran en la factura (línea "Descuentos y rebajas").

**CAI y facturas** (detalle legal en `docs/SAR.md`)
- Lo que se imprime en 80 mm es una **Factura (tipo 01)**. El Ticket (09) es solo para cajas registradoras con memoria fiscal.
- El número tiene el formato `000-001-01-00000001`: establecimiento (tienda) - punto de emisión (caja) - tipo de documento - correlativo.
- El correlativo sale de `series_documento` (uno por caja y tipo de documento) dentro de una transacción. Nunca puede haber dos facturas con el mismo número ni huecos.
- No se emite factura si no hay un rango CAI vigente que cubra el siguiente número (vencido o agotado). La pantalla avisa con anticipación.
- Ventas a consumidor final de más de L 10,000 piden nombre y documento de identidad.
- Las facturas del periodo se exportan en archivo de texto para el SAR (Art. 53 num. 5 del Reglamento).
- **Aviso de documentos no usados (Art. 42):** pantalla y exportación con los rangos CAI vencidos o dados de baja
  con números sin usar, para notificar al SAR en los primeros 10 días hábiles del mes siguiente.
- **Resumen de ventas (Art. 38, papel térmico):** reporte exportable por periodo (facturas emitidas, anuladas,
  notas de crédito, totales por tarifa) para entregar al SAR cuando lo pida.
- Anular una factura no borra nada. Cambia `estado` a `anulada` (con motivo y fecha), conserva el número y devuelve el stock con un movimiento de kardex.
- La anulación es para facturas con errores. Las devoluciones van con **Nota de Crédito (06)**: lleva su propio CAI y su propia serie,
  referencia la factura original (CAI, número y fecha), pide motivo y el RTN del comprador, y devuelve el stock con un movimiento de kardex `devolucion`.
  Cómo devolver a un consumidor final sin RTN: pendiente con el contador del piloto.

**Caja e inventario**
- Cada caja tiene como máximo una sesión abierta. Así lo exige el índice único parcial `una_sesion_abierta`.
- Cada venta pertenece a una sesión abierta.
- Cada venta descuenta existencias y registra su movimiento de kardex en la misma transacción.

**Fechas**
- Las fechas se guardan en UTC.
- Los reportes y cierres usan la hora de Honduras (UTC−6, `America/Tegucigalpa`).

**RTN**
- Tiene 14 dígitos. Es opcional en el consumidor final.

**Nombre comercial**
- Nunca se escribe en el código ni en las vistas.
- Se lee de `Rails.configuration.x.app_name` (variable `APP_NAME`), igual que el logo.

## Fase 1: pruebas y criterios de aprobación

La Fase 1 se aprueba cuando se cumplen dos condiciones: todas las pruebas automatizadas pasan, y una persona de la tienda piloto completa un día simulado de operación sin errores.

| Área | Qué se prueba | Criterio de aprobación |
|---|---|---|
| ISV | Venta con productos exentos, al 15 % y al 18 % | El desglose y el total cuadran al centavo con el cálculo manual |
| CAI | 50 ventas simultáneas en 3 cajas | Los correlativos son únicos y consecutivos, sin huecos |
| CAI | Rango vencido o agotado | El sistema bloquea la venta y muestra el aviso |
| Caja | Apertura, ventas, gastos y cierre | Efectivo esperado = fondo + ventas en efectivo + entradas − salidas |
| Caja | Conteo con faltante y con sobrante | La diferencia se guarda |
| Caja | Conteo con faltante y con sobrante | La diferencia aparece en el reporte por cajero |
| Inventario | Venta, compra, traslado, ajuste, anulación y devolución | Existencias = suma del kardex por bodega |
| Nota de crédito | Devolución parcial de una factura con RTN | Usa la serie 06, referencia la factura, devuelve el stock y resta en el cierre y los reportes |
| Roles | Un cajero intenta ver reportes o ajustar inventario | Acceso denegado |
| Roles | Un usuario es admin en la empresa A y cajero en la B | En cada empresa tiene solo los permisos de esa membresía |
| Multi-tenant | Un usuario de la empresa A busca datos de la empresa B | No ve nada; una prueba automatizada lo confirma |
| Multi-tenant | Un usuario con membresía en A y B | Solo ve los datos de la empresa activa |
| Multi-tenant | La sesión apunta a una empresa sin membresía, o la membresía está desactivada | Se rechaza y vuelve a escoger empresa o al login |
| Reportes | Cierre diario, semanal y mensual | Coinciden con la suma de facturas del periodo en hora de Honduras |
| Factura de 80 mm | Impresión en impresora térmica de 80 mm | Legible; pasa `invoicehn` `validate!` y muestra los datos del Art. 10 (emisor, CAI, rango, fecha límite, destino de ejemplares) |
| ISV | Carrito con precios redondos (L 10.00, L 11.00, L 21.50) | El total de la factura es igual a la suma de los precios de góndola |
| Rendimiento | Cobro en caja con 5,000 productos cargados | Responde en menos de 300 ms |
| Respaldo | Restaurar la base desde el respaldo | La base restaurada abre y los totales coinciden |
| SAR Art. 42 | Un rango CAI vencido con números sin usar | Aparece en el aviso con el rango sin usar exacto |
| SAR Art. 38 | Resumen de ventas de un mes | Coincide con la suma de facturas, anuladas y notas de crédito del periodo |

- [ ] Todas las pruebas de Minitest y los system tests pasan (`bin/rails test:all`)
- [ ] Día simulado con la tienda piloto: más de 100 ventas, 2 cierres de caja y 1 traslado
- [ ] El contador de la tienda piloto revisa la factura de 80 mm
- [ ] Jorge aprueba el paso a la Fase 2

## Fase 2: paso a DigitalOcean

La app aprobada se despliega con Kamal en un droplet. La base de datos vive en un volumen persistente y los respaldos salen hacia otros proveedores.

1. Crear un droplet Ubuntu 24.04 de 2 GB en Nueva York (`nyc3`; Atlanta no ofrece ese tamaño), con llave SSH, usando `doctl`. Asignarle una **Reserved IP** de DigitalOcean. Comandos en `RUNBOOK.md`.
2. El DNS se queda en Namecheap (decisión del 6 de diciembre de 2026): registro A de `app.corporativo504.com` a la Reserved IP.
3. Crear un token de GitHub con permiso `write:packages` para usar `ghcr.io` como registro de imágenes.
4. En `config/deploy.yml`, poner la Reserved IP. El usuario de GitHub (`jorgepadilla`) y el host ya están.
5. Poner los secretos en `~/.config/corporativo504/kamal.env`, fuera del repo. `.kamal/secrets` los lee con `bin/kamal-secreto`:
   - `KAMAL_REGISTRY_PASSWORD`
   - las llaves, buckets y endpoints de R2 y de B2

   `RAILS_MASTER_KEY` sale de `config/master.key`. Nunca se suben al repositorio.
6. Hecho: `plugin :litestream` en `config/puma.rb` y `config/litestream.yml` en formato de Litestream 0.5.
7. `bin/provision IP` y el primer despliegue con `kamal setup`. Los siguientes, con `kamal deploy`. Producción arranca vacía: solo el usuario plataforma (`plataforma:crear_usuario`).
8. Cargar los datos reales de la tienda piloto (productos y CAI). Repetir la prueba de restauración, ahora en producción.

## Respaldos y restauración

Los datos se guardan en tres lugares independientes de DigitalOcean. Así, ni una cuenta suspendida ni un servidor perdido borran una sola factura.

| Copia | Dónde | Frecuencia | De qué protege |
|---|---|---|---|
| Litestream | Cloudflare R2 (bucket `corporativo504-backups`) | Continua (segundos), con 30 días de historial | Pérdida del servidor o de la cuenta de DO |
| Job nocturno (`RespaldoNocturnoJob`: `VACUUM INTO` + gzip de la base principal **y** la de la cola) | Backblaze B2 | Diario, 2 a. m. hora de Honduras | Falla de Litestream o de R2 |
| Copia propia | Disco o servidor en casa, con `rclone` | Semanal | Cierre de cualquier proveedor |

- Se respaldan `storage/production.sqlite3` y `storage/production_queue.sqlite3`. La caché y el cable no se respaldan.
- El job nocturno se programa en `config/recurring.yml` con `every day at 2am America/Tegucigalpa`.
- Una vez al mes se prueba una restauración completa y se anota la fecha.
- DO, R2 y B2 se pagan con cargo automático, con dos tarjetas registradas.

## Operación: deploys, monitoreo y escalamiento

Los deploys normales no cortan el servicio. kamal-proxy levanta el contenedor nuevo, espera a que responda y solo entonces le pasa el tráfico.

Interrumpen el servicio: el cambio de servidor, las restauraciones, el resize del droplet y un reinicio por parche. Todas van en la ventana de mantenimiento del domingo.

- **Deploys:** en cualquier momento, siempre con `bin/rails test:all` en verde antes de `kamal deploy`.
- **Migraciones:** solo hacia adelante y compatibles con la versión anterior. `bin/docker-entrypoint` corre `db:prepare` al arrancar.
- **Monitoreo:**
  - Honeybadger o AppSignal para errores
  - UptimeRobot para disponibilidad
  - las gráficas del droplet en DO
- **Alertas de negocio:**
  - rango CAI a 30 días de vencer o con menos de 500 facturas disponibles
  - productos bajo el mínimo

**Cuándo escalar:** se usa Resize → "CPU and RAM only" en la ventana del domingo (corta el servicio unos minutos), y después se ajusta `WEB_CONCURRENCY` a la cantidad de CPU.

| Señal | Umbral | Acción |
|---|---|---|
| RAM | Más de 80 % sostenido | Subir al siguiente plan |
| CPU en hora pico | Más de 70 % | Subir al siguiente plan |
| Tiempo de cobro | Más de 300 ms | Revisar consultas; si no basta, subir de plan |
| Errores `SQLITE_BUSY` | Cualquiera que se repita | Revisar transacciones largas |
| Un droplet ya no alcanza | — | Segundo droplet para clientes nuevos (`destinations` de Kamal) |

## Runbook de operación

Hay que crear `RUNBOOK.md` en la raíz del repositorio con estos procedimientos, y un script `bin/provision` que prepare el servidor. Nada se configura a mano en el servidor: todo cambio pasa primero por el repositorio.

**Ventana de mantenimiento**
- Domingos de 6:00 a 9:00 a. m., hora de Honduras.
- Se avisa al cliente con 48 horas de anticipación.
- No hay mantenimiento en los 2 últimos ni en los 2 primeros días del mes, ni del 15 de diciembre al 5 de enero.

**Preparación del servidor (`bin/provision`)**
- `unattended-upgrades` instala parches de seguridad solo, pero **sin reinicio automático** (`Automatic-Reboot "false"`).
  Si un parche pide reinicio, se hace en la ventana del domingo (6:00–9:00 a. m.), fuera de las fechas de blackout.
- `fail2ban`.
- SSH solo con llave (`PasswordAuthentication no`).
- `sqlite3` instalado.
- Cloud Firewall de DigitalOcean con solo los puertos 22, 80 y 443 abiertos.
- El dominio apunta a la Reserved IP, nunca a la IP del droplet. El droplet nuevo tiene que estar en el mismo datacenter.

**Cambio planeado de servidor** (una vez al año, en la ventana del domingo)
1. Crear el droplet nuevo en el mismo datacenter y correr `bin/provision`.
2. Correr `kamal server bootstrap -h IP_NUEVA`. Instala Docker sin arrancar la app.
3. Detener la app vieja con `kamal app stop -h IP_VIEJA`.
4. En el servidor viejo, dentro de `/var/lib/docker/volumes/corporativo504_storage/_data`, correr `sqlite3 production.sqlite3 "PRAGMA wal_checkpoint(TRUNCATE);"`.
5. En el servidor nuevo, crear el volumen con `docker volume create corporativo504_storage`. Después copiar `production.sqlite3` y `production_queue.sqlite3` con `rsync` a la misma ruta.
6. Cambiar la IP en `config/deploy.yml` y correr `kamal deploy`.
7. Mover la Reserved IP al droplet nuevo.
8. Verificar que coincidan la última factura, la cantidad de productos y el último cierre de caja.
9. Dejar el droplet viejo apagado 7 días antes de destruirlo.

**Desastre (el servidor murió)**
1. Crear un droplet nuevo, correr `bin/provision` y después `kamal server bootstrap -h IP_NUEVA`.
2. Correr `kamal build push`.
3. Restaurar desde R2 **antes** de arrancar la app: `kamal app exec -h IP_NUEVA "bin/rails litestream:restore -- -database storage/production.sqlite3"`.
4. Correr `kamal deploy`, mover la Reserved IP y verificar como en el paso 8 anterior.

Regla: la base de datos se coloca en el servidor nuevo antes de que la app arranque ahí. Si la app arranca primero, crea una base vacía, y Litestream podría respaldar esa base vacía encima de la buena.

Dos cosas se confirman en la prueba de restauración de la Fase 1, con las versiones instaladas: el comando exacto de restauración y que `kamal app exec` monte el volumen. Si hace falta, se corrigen en `RUNBOOK.md`.

## Costos y checklist final

La operación cuesta unos $12–13 al mes con el droplet de 2 GB. La Fase 1 no tiene costo de infraestructura.

| Concepto | Costo aprox. (USD) |
|---|---|
| Droplet de 2 GB (DigitalOcean) | $12 al mes |
| Cloudflare R2 (Litestream) | $0–1 al mes |
| Backblaze B2 (respaldo nocturno) | Menos de $1 al mes |
| Dominio `corporativo504.com` | $15.98 al año en Namecheap; $10.46 al año si se transfiere a Cloudflare después del 3 de febrero de 2027 |

Se puede arrancar con el droplet de 1 GB ($6) mientras haya 1–3 tiendas, con `WEB_CONCURRENCY=1`.

- [ ] Fase 1 aprobada (todos los criterios en verde)
- [x] DNS: se queda en Namecheap
- [ ] Droplet creado, Reserved IP asignada, `app.corporativo504.com` apuntando y SSL activo
- [ ] Litestream replicando a R2 (verificado con `litestream:generations`)
- [ ] Job nocturno subiendo a B2 (verificado el primer archivo)
- [ ] Restauración probada en producción
- [ ] Monitoreo y alertas configurados
- [ ] Tienda piloto operando en producción
