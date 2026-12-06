# Decisiones tomadas (diciembre 2026)

## Producto y negocio
- **Mercado:** negocios pequeños de Honduras. El esquema es mínimo a propósito.
- **Precios:** en **USD** porque el lempira se devalúa, y **modulares por tienda**. Hay tres planes (Básico, Pro y Total) y los módulos se activan con `tiendas.modulos`.
- **Nombre comercial:** pendiente. Los candidatos son "Corporativo 504" e "Imperio POS". En el código va como `APP_NAME`.
- **Dominio:** `corporativo504.com`, comprado en Namecheap el 5 de diciembre de 2026.
  - La app vive en `app.corporativo504.com` y la raíz queda para la página de ventas.
  - El DNS se maneja en Cloudflare.
  - Después del 3 de febrero de 2027 se transfiere el dominio a Cloudflare para renovar a $10.46 en vez de $15.98.
- **Competidor de referencia:** PulpiGo, un POS para pulperías en Honduras.
- **Papel térmico:** a cada cliente se le dice qué papel usar, y si lo necesita se lo vendemos.
  El Art. 38 exige que el negocio presente al SAR una certificación **del proveedor del papel** (vida de la impresión ≥ 5 años).
  Si revendemos, nosotros somos ese proveedor y tenemos que poder entregar la certificación, respaldada por la ficha del fabricante.
  Productos, precios e impresoras: `docs/HARDWARE.md`.

## Facturación SAR (diciembre 2026)
- Se usa la gem **`invoicehn`** de Jorge para todo lo fiscal. Lo que la app necesite se le agrega a la gem (Fase 0 del plan).
  Repositorio local: `~/Documents/AI/invoicehn-gem` (GitHub `JorgePadilla/invoicehn`).
- Lo que se imprime en 80 mm es una **Factura (01)**, no un Ticket (09).
- Precios con ISV incluido; la gem tendrá un modo para calcular base e ISV por tarifa a partir de esos precios.
  Las notas de crédito y débito heredan el modo de la factura original (se rechazan si se indica otro).
  Se acepta que en ~13 % de los casos el ISV impreso difiera en un centavo de "tasa × base impresa": el total siempre cuadra con la góndola.
- **Devoluciones con Nota de Crédito (06) entran al MVP.** La anulación queda solo para facturas con errores.
- Requisitos legales y fuentes en `docs/SAR.md`.

## Usuarios y acceso (diciembre 2026)
- **Un correo para todo el sistema** (opción A). Un usuario puede trabajar en varias empresas y tiendas.
- `usuarios` es global; `membresias` guarda empresa, rol y tienda (o todas) de cada usuario.
- **Un rol por usuario en cada empresa** (por ahora). No hay roles distintos por tienda dentro de la misma empresa.
- Después del login se escoge la empresa si hay más de una. La empresa activa se verifica contra `membresias` en cada request.

## Técnica
- Rails 8 + Hotwire + SQLite (WAL), multi-tenant con `acts_as_tenant`. Detalle en `docs/PLAN.md`.
- UI con Flowbite sobre Tailwind y ViewComponent. El color primario es `#4F46E5` (paleta "Vidrio Claro", ver sección UI).
- **Ilustraciones:** las de Flowbite (https://flowbite.com/illustrations/), SVG con versión clara y oscura.
  Se usan en estados vacíos, errores 404/500, mantenimiento, login y confirmaciones.
  Licencia: según Flowbite son MIT; confirmar el archivo LICENSE antes de copiarlas al repo.
- **Multi-tenant:** todas las tablas de negocio llevan `empresa_id`, también las hijas
  (`existencias`, `factura_items`, `pagos`, `movimientos_caja`), para que `acts_as_tenant`
  las aísle sin depender del registro padre. `existencias` lleva `id` propio.
- Hosting en un droplet de DigitalOcean de 2 GB ($12) con Reserved IP, desplegado con Kamal 2.
- Los respaldos van **fuera de DigitalOcean**, para no perder datos si la cuenta se suspende:
  - Litestream hacia Cloudflare R2
  - un respaldo nocturno hacia Backblaze B2
  - una copia semanal en casa
- Se descartaron:
  - Render, porque con disco persistente los deploys cortan el servicio
  - IBM Cloud
  - Lambda o serverless, porque no encaja con SQLite y no abarata nada a esta escala

## Contrato con clientes
- **Ventana de mantenimiento:** domingos de 6:00 a 9:00 a. m., hora de Honduras, con aviso de 48 horas. Nada de trabajo de madrugada.
- **Fechas sin mantenimiento (blackout):**
  - los 2 últimos y los 2 primeros días de cada mes, por los cierres
  - del 15 de diciembre al 5 de enero
- Los deploys normales no tienen caída y se pueden hacer en cualquier momento. Solo el cambio de servidor y las restauraciones van en la ventana del domingo.

## UI (diciembre 2026)
- **Requisito:** UI animada, súper moderna y futurista. Flowbite sigue como base de componentes; lo futurista va como tema y animaciones encima.
- Las animaciones salen de CSS, Turbo y Stimulus (sin Node). En caja deben ser cortas y no frenar el siguiente escaneo (cobro < 300 ms);
  las largas solo en momentos raros (venta completada, login). Se respeta "reducir movimiento" del sistema.
- La factura de 80 mm siempre en negro sobre blanco, sin tema.
- **Paleta: "Vidrio Claro"** (opción 4 de `docs/paletas.html`), elegida por ser la más legible con luz fuerte de tienda:
  fondo `#EEF2F9`, superficie `#FFFFFF`, borde `#D5DCEB`, texto `#0F172A`, texto tenue `#5B6782`,
  primario índigo `#4F46E5` (reemplaza al `#1A56DB` de los bosquejos), acento cian `#0891B2`,
  éxito `#059669`, aviso `#B45309`, error `#DC2626`. Todas pasan contraste WCAG AA.

## Fase 1: decisiones del 5 de diciembre de 2026
- **Versiones:** Ruby 4.0.10 (última 4.x estable) y Rails 8.1.4.x. Si alguna gem del stack no funciona con Ruby 4, se usa Ruby 3.4.x.
- **Nombre técnico:** `corporativo504` (módulo `Corporativo504`, servicio y volumen de Kamal `corporativo504`). El nombre visible sale de `APP_NAME`.
- **Repositorio:** privado `JorgePadilla/corporativo504`; CI corre `bin/qa --final` en cada PR (sin las pruebas de rendimiento: `QA_SIN_RENDIMIENTO=1`).
- **Efectivo y vuelto:** `pagos.monto_centavos` = lo aplicado a la factura; `efectivo_recibido_centavos` y `vuelto_centavos` aparte.
- **Permisos por rol (Pundit):**
  | Rol | Puede |
  |---|---|
  | admin | todo: usuarios, CAI, tiendas, cajas, configuración, más lo de abajo |
  | supervisor | vender, abrir y cerrar cualquier caja de su tienda, anular facturas, notas de crédito, reportes y cifras de ventas, ver inventario, aprobar diferencias de cierre |
  | cajero | vender, abrir y cerrar **su** caja, ver productos y precios, reimprimir **sus** facturas (no anula, no ve reportes ni cifras de ventas, no ajusta inventario) |
  | bodeguero | productos, compras, ajustes, traslados, kardex (no vende, no ve reportes ni cifras de ventas) |

  Todos ven el panel; las cifras de ventas (panel incluido) solo con `ver_ventas` (admin y supervisor).
- **Semana de los reportes:** lunes a domingo.
- **Administración del SaaS:** usuario `plataforma` con una consola mínima para crear empresas y tiendas y asignar plan y módulos. El cobro queda fuera del MVP.
- **Crédito:** solo como forma de pago, sin cuentas por cobrar.
- **Compras:** entrada de inventario con costo que actualiza el costo promedio; proveedor como texto, sin tabla de proveedores.
- **Devolución a consumidor final sin RTN:** bloqueada con aviso (hasta hablar con el contador del piloto). La anulación sigue disponible para errores.
- **Impresión:** `window.print()` en la Fase 1. CloudPRNT (Star, para tabletas) después.
- **Stock negativo al vender:** se permite, con aviso.
- **Pantallas que se agregan:** login, selección de empresa, usuarios y membresías, CAI / SAR, consola plataforma.

## Pendientes (sin decidir)
- **Impresora estándar:** Star TSP143IV recomendada (ver `docs/HARDWARE.md`).
- **Papel de reventa:** pedir a KralImports la carta con el grado Koehler; si no, Blue4est.
- **Funciones SAR fuera de la Fase 1:** aviso de documentos no usados (Art. 42) y resúmenes de ventas por papel térmico (Art. 38).
- **Devolución a consumidor final:** consultar al contador del piloto.
- **CAI y factura de ejemplo** de la tienda piloto para validar campos.
- **Contradicciones a corregir en Fase 2:** el comentario de `deploy.yml` apunta el DNS a la IP del droplet (debe ser la Reserved IP);
  el job nocturno usa `RESPALDO2_*` que `deploy.yml` no declara y solo respalda la base principal;
  el reinicio automático de las 3 a. m. y el resize nocturno cortan el servicio fuera de la ventana del domingo.
- **Licencia de las ilustraciones de Flowbite:** confirmar el archivo LICENSE.
