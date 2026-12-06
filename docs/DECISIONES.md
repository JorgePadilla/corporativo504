# Decisiones tomadas (diciembre 2026)

## Producto y negocio
- **Mercado:** negocios pequeños de Honduras. El esquema es mínimo a propósito.
- **Precios:** en **USD** porque el lempira se devalúa, y **modulares por tienda**. Hay tres planes (Básico, Pro y Total) y los módulos se activan con `tiendas.modulos`.
- **Nombre comercial: "Corporativo 504"** (decidido el 5 de diciembre de 2026). Coincide con el dominio. En el código se sigue leyendo de `APP_NAME` (valor por omisión "Corporativo 504").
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
- Precios con ISV incluido: `invoicehn` 0.3.0 (publicada) calcula base e ISV por tarifa a partir de esos precios (`prices_include_isv: true`).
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
  éxito `#059669`, aviso `#B45309`, error `#DC2626`.
  **Contraste WCAG AA (texto pequeño ≥ 4.5:1) sobre blanco:** texto `#0F172A`, tenue `#5B6782` (5.7:1), primario (6.3:1),
  aviso (5.0:1) y error (4.8:1) cumplen. El **acento `#0891B2` (3.7:1) y el éxito `#059669` (3.8:1) solo cumplen para
  texto grande (≥ 18.66 px en negrita o ≥ 24 px) o íconos** (3:1). Sobre el fondo `#EEF2F9` bajan (aviso 4.47, error 4.3,
  acento 3.3, éxito 3.4): el texto pequeño va sobre superficie blanca o usa un tono más oscuro.
  El tema no tiene variantes oscuras de acento ni éxito: el texto pequeño usa los tonos de Tailwind
  `text-cyan-800` (acento), `text-emerald-700` (`#047857`, 5.5:1; éxito) y `text-red-700` (error sobre fondos suaves),
  como ya hacen `BadgeComponent` y `MoneyComponent` (cifras con signo en tablas).

## Fase 1: decisiones del 5 de diciembre de 2026
- **Versiones:** Ruby 4.0.10 (última 4.x estable) y Rails 8.1.4.x. Si alguna gem del stack no funciona con Ruby 4, se usa Ruby 3.4.x.
- **Nombre técnico:** `corporativo504` (módulo `Corporativo504`, servicio y volumen de Kamal `corporativo504`). El nombre visible sale de `APP_NAME`.
- **Repositorio:** **público** https://github.com/JorgePadilla/corporativo504 (cambiado de privado el 5 de diciembre). `main` está protegida:
  solo entra por PR con el check `qa` en verde. CI corre `bin/qa --final` en cada PR (sin las pruebas de rendimiento: `QA_SIN_RENDIMIENTO=1`).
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
- **Impresión:** `window.print()` desde PC (Windows o Mac). Con la Rongta RP326 **no se imprime desde tabletas**; CloudPRNT solo aplicaría si algún cliente usa una Star.
- **Stock negativo al vender:** se permite, con aviso.
- **Pantallas que se agregan:** login, selección de empresa, usuarios y membresías, CAI / SAR, consola plataforma.
- **Hardware estándar:** impresora **Rongta RP326** (~$100, USB/serial/Ethernet, corte automático, gaveta) y papel **Koehler** (KralImports, $1.60/rollo)
  si el vendedor entrega la carta del grado; mientras tanto Blue4est. El cliente necesita una PC para imprimir. Detalle en `docs/HARDWARE.md`.
- **Funciones SAR que entran a la Fase 1:** aviso de documentos no usados (Art. 42) y resumen de ventas por papel térmico (Art. 38).
- **Fase 2 corregida:** el DNS apunta a la Reserved IP; `deploy.yml` declara las llaves de B2; el respaldo nocturno incluye la base de la cola;
  no hay reinicio automático (los reinicios y el resize van en la ventana del domingo).

## Pendientes (sin decidir)
- **Papel de reventa:** pedir a KralImports la carta con el grado Koehler; si no la dan, buscar un distribuidor que certifique.
- **Devolución a consumidor final sin RTN:** consultar al contador del piloto.
- **CAI y factura de ejemplo** de la tienda piloto para validar campos.
- **Licencia de las ilustraciones de Flowbite:** confirmar el archivo LICENSE.
