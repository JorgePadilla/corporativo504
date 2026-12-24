# Decisiones tomadas (diciembre 2026)

## Producto y negocio
- **Mercado:** negocios pequeños de Honduras. El esquema es mínimo a propósito.
- **Precios:** en **USD** porque el lempira se devalúa, y **modulares por tienda**. Hay tres planes (Básico, Pro y Total) y los módulos se activan con `tiendas.modulos`.
  - Venta, caja, facturación, catálogo de productos y exportaciones al SAR van en todos los planes.
  - Módulo `inventario` (Pro y Total): existencias, costos, bodegas, kardex, compras, ajustes y traslados.
  - Módulo `reportes` (Total): cierres y diferencias de caja. Un reporte cubre solo las tiendas que tienen el módulo.
  - Las políticas lo verifican (`ApplicationPolicy#modulo?`): basta que alguna tienda de la membresía tenga el módulo.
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
- **Devolución completa en varias notas de crédito parciales** (resuelto con `invoicehn` 0.4.0, 6 de diciembre de 2026):
  - El store implementa `credit_notes_for`. Con eso la gem rechaza una nota que devuelva más de lo que queda (cantidad por línea, dinero por tarifa o en total) y redondea cada nota para que todas sumen lo cobrado.
  - Cada línea de la nota lleva un **ajuste por redondeo** de a lo más ±2 centavos. Se imprime junto a la línea y va en `documento`; `factura_items.total_centavos` ya lo incluye. Ejemplo: 1.25 lb a L 33.33 = L 41.66, y cinco notas de 0.25 lb suman L 41.66.
  - La nota que devuelve lo último de una tarifa toma la base y el ISV que quedan. El neto del periodo por tarifa queda en cero para una venta devuelta entera.
  - El descuento de la factura se devuelve en proporción acumulada (`Linea#descuento_para`). Ya no se usa el descuento para absorber diferencias de redondeo.
- **Renovación del CAI:** si el siguiente número cae en un CAI vencido o dado de baja y la caja ya tiene un CAI vigente que empieza después de ese rango, la emisión salta al inicio del CAI vigente.
  - El salto va dentro del mismo savepoint de la emisión.
  - Los números que quedan sin usar se informan con el aviso del Art. 42.
  - Un CAI vigente que se traslapa con el muerto no es una renovación: la caja sigue bloqueada y el aviso pide ajustar la numeración.
  - **Ajustar numeración** (Administración › Rangos CAI, solo admin): si ningún CAI vigente cubre el siguiente número y el primer CAI vigente empieza después (p. ej. 1..300 agotado y llegó 401..1400), el admin pasa la serie a `rango_inicial - 1` de ese CAI.
    Solo hacia adelante y sin documentos en el hueco. Los números saltados que eran de un CAI vencido o dado de baja salen en el aviso del Art. 42; los que no eran de ningún CAI no se avisan.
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
  primario índigo `#4F46E5` (reemplaza al `#1A56DB` de los bosquejos), acento cian `#0E7490`,
  éxito `#047857`, aviso `#92400E`, error `#B91C1C`. Todos los tonos de texto pasan WCAG AA (4.5:1) sobre la superficie y sobre el fondo
  (`test/integration/ui/contraste_test.rb`). El QA final oscureció el acento (antes `#0891B2`), el éxito (`#059669`), el aviso (`#B45309`)
  y el error (`#DC2626`): no llegaban a AA en texto pequeño, por ejemplo en el vuelto de la caja.
  Los tonos de Tailwind que usan algunos componentes para texto pequeño (`text-emerald-700`, `text-cyan-800`) también cumplen.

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
  | supervisor | vender, abrir y cerrar cualquier caja de su tienda, anular facturas, notas de crédito, reportes y cifras de ventas, ver inventario, aprobar diferencias de cierre (de turnos ajenos), autorizar con su PIN descuentos que pasan del límite |
  | cajero | vender, abrir y cerrar **su** caja, ver productos y precios, reimprimir **sus** facturas (no anula, no ve reportes ni cifras de ventas, no ajusta inventario) |
  | bodeguero | productos, compras, ajustes, traslados, kardex (no vende, no ve reportes ni cifras de ventas) |
  | contador | solo en empresas con el módulo de contabilidad (23 de diciembre de 2026): libros, partidas, cierres de mes, proveedores y bancos; y en solo lectura facturas, inventario, kardex, reportes, SAR y cifras de ventas. Ve todas las tiendas. No vende ni abre caja |

  Todos ven el panel; las cifras de ventas (panel incluido) solo con `ver_ventas` (admin y supervisor).
  **Nadie aprueba la diferencia de cierre de su propio turno, tampoco el admin** (QA final). En un negocio con un solo
  admin que también cobra, sus faltantes y sobrantes quedan pendientes hasta que otro supervisor o admin los revise.
  Quedar pendiente no bloquea nada.
- **Semana de los reportes:** lunes a domingo.
- **Administración del SaaS:** usuario `plataforma` con una consola mínima para crear empresas y tiendas y asignar plan y módulos. El cobro queda fuera del MVP.
- **Crédito:** solo como forma de pago, sin cuentas por cobrar (cambia con el módulo de contabilidad, 23 de diciembre de 2026: cuentas por cobrar en su fase 6).
- **Compras:** entrada de inventario con costo que actualiza el costo promedio; proveedor como texto, sin tabla de proveedores (cambió el 8 de diciembre de 2026: ver "Llantera, cliente 2").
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

## Tarifas del ISV (6 de diciembre de 2026)
- Los productos de los demos llevan la tarifa que les da la Ley del ISV vigente, con el detalle y las fuentes en `docs/SAR.md`, sección "Exenciones y tarifas del ISV":
  - **Exentos:** los productos de la canasta básica del Anexo I (el seed anota el numeral de cada uno).
  - **18 %:** el alcohol y los cigarrillos.
  - **15 %:** lo que no está en el Anexo I.
- El formulario de producto trae una guía corta de la ley junto al campo "Impuesto". La tarifa la decide el negocio con su contador; el sistema no la infiere.
- **Clínica dental (pendiente de confirmar con el contador o con una consulta al SAR):**
  - Los servicios clínicos van exentos como "demás servicios médicos, de diagnóstico y quirúrgicos" (Art. 15 d).
  - El blanqueamiento estético va al 15 %.
  - Los productos de higiene bucal van al 15 %.

## Fase 2: decisiones del 6 de diciembre de 2026
- **Arranque de la Fase 2** aprobado por Jorge. Lo pendiente de la Fase 1 (día simulado, revisión del contador, impresión real) sigue abierto y no bloquea.
- **DigitalOcean con `doctl`:** droplet de 2 GB en Nueva York (`nyc3`; Atlanta no tiene el tamaño de 2 GB/$12), Reserved IP `129.212.154.155` y Cloud Firewall (22, 80 y 443) por tag `corporativo504`, en el team **Jorge Padilla** (contexto `doctl` `jorge`). El 7 de diciembre se mudó desde el team de un cliente, donde se había creado por error con el token equivocado.
- **DNS:** se queda en Namecheap (un registro A de `app`). Ya no se mueve a Cloudflare.
- **Respaldos:** R2 (Litestream) y B2 (nocturno) desde el primer día. El nocturno también sube los archivos de Active Storage (`archivos.tar.gz`), que Litestream no copia.
- **Secretos:** en `~/.config/corporativo504/kamal.env` (fuera del repo), leídos por `bin/kamal-secreto`. Buckets y endpoints también van como secretos, para no publicar el id de la cuenta en el repo público.
- **Datos:** producción arranca vacía, solo con el usuario plataforma real (`bin/rails plataforma:crear_usuario`). Sin empresa demo. Excepción desde el 13 de diciembre de 2026: las cuentas de prueba de "Cuentas demo en producción".
- **Correo:** sin SMTP por ahora. Bloquea dar de alta usuarios de clientes (crean su contraseña por correo). Pendiente escoger proveedor.
- **Paginación:** páginas numeradas, selector de 25/50/100 por página, solo se recarga la tabla (Turbo Frame), con código propio (sin gem). Va a Inventario, Facturas, Notas de crédito y Cierres. Pendiente de planear.


## Etiquetas y escaneo (6 de diciembre de 2026, prospecto llantera)
- **Etiqueta por modelo:** todas las unidades del mismo producto (por ejemplo, la llanta 205/55R16 de una marca) llevan el mismo código. No se rastrea cada unidad por serie.
- **El símbolo guarda solo `productos.codigo`.** La pistola lo teclea y manda Enter; la app busca por código exacto, como ya hacía el POS.
- **Formato por empresa** (`empresas.formato_etiqueta`):
  - **QR** es el formato por defecto, con la gem `rqrcode`, aprobada por Jorge. Necesita pistola 2D.
  - **Code 128** se genera con código propio, para clientes con pistolas 1D viejas.
- **Tamaño del rollo por empresa** (`empresas.tamano_etiqueta`): 50×25 mm, 100×50 mm o 100×150 mm (4"×6", agregado el 8 de diciembre de 2026 para la impresora grande). Es el tamaño que viene marcado; al imprimir se puede escoger otro, porque un negocio puede tener una impresora chica y una grande.
- **Permiso `imprimir_etiquetas`:** admin, supervisor y bodeguero.
- **Códigos recomendados:** solo letras A–Z y números. La pistola USB se comporta como un teclado de EE. UU., y con la PC en teclado latinoamericano caracteres como `/`, `-` o `'` salen cambiados.

## Llantera, cliente 2 (8 de diciembre de 2026)
- **Proveedores en tabla** (`proveedores`, con código A–Z y 0–9). La compra elige uno (`compras.proveedor_id`) y sigue
  guardando el nombre como texto (`compras.proveedor`), que es lo que leen las compras viejas, el kardex y los filtros.
  El código del proveedor se imprime en la etiqueta junto al QR, para saber a quién se le compró una llanta (garantías).
- **Sin lotes:** el costo sigue siendo el promedio por producto. El QR sigue guardando solo `productos.codigo`.
- **Medida y condición** en productos (`medida` texto libre en mayúsculas, `condicion` nueva | usada, ambas opcionales).
  La medida sirve de talla o presentación en otros giros. El ISV exento de las usadas se pone por producto, si el
  contador del cliente lo confirma.
- **Costo en clave:** la etiqueta puede imprimir el costo cifrado con una clave de 10 letras de la empresa
  (`empresas.clave_costo`; la 1.ª letra es el 1, la 10.ª el 0). Apagado por defecto; el costo nunca va en el QR.
- **Conteo físico** (`conteos_inventario`, `conteo_lineas`): abierto → cerrado (guarda la existencia del sistema; lo no
  contado es 0) → aplicado por un admin (cada diferencia es un `ajuste` con referencia `CONTEO-<id>`) o cancelado.
  Permisos `contar_inventario` (admin, supervisor, bodeguero) y `aplicar_conteo` (admin).
- **Caja chica por tienda** (`cajas_chicas`, `movimientos_caja_chica`): fondo fijo aparte del efectivo de ventas; gastos
  con categoría y comprobante, reposiciones y ajustes. Reponer desde la caja de ventas registra además una salida del
  turno (`movimiento_caja_id`) para que el arqueo cuadre. Permisos `usar_caja_chica` (admin, supervisor) y
  `administrar_caja_chica` (admin).
- **No se construyen** recibos de venta que no se declaran ni facturas de "ajuste" con numeración manual para nivelar
  lo declarado: toda venta se factura con CAI (Art. 9, `docs/SAR.md`); al cliente sin RTN, factura a consumidor final.
  Si hace falta un documento que no sea venta, sería una cotización o proforma, que no mueve inventario.

## Cotizaciones / proformas y elección en caja (9 de diciembre de 2026)
- **Selector explícito en caja (`Consumidor Final` vs. `Con RTN`):** antes de cobrar e imprimir, el cajero indica si la
  venta va a consumidor final o con RTN (14 dígitos + razón social obligatorios en modo `Con RTN`). Ambas son Factura
  (01) con CAI.
- **Cotizaciones / proformas (`cotizaciones`, `cotizacion_items`):** correlativo propio por empresa (`COT-000001`),
  vigencia por defecto de **15 días** (1 a 90), impresión en **80 mm** y en **PDF tamaño carta** (mayoreo), siempre con
  la leyenda **`COTIZACIÓN / PROFORMA — SIN VALIDEZ FISCAL`** y sin CAI.
- **Sin movimiento fiscal ni de stock al cotizar:** emitir una cotización no avanza `series_documento`, no registra
  `pagos` ni `movimientos_inventario`, y no entra a los cierres ni a los reportes del SAR.
- **Conversión en un clic a Factura (01):** al cargar la cotización en una caja abierta y cobrarla, consume el siguiente
  número de CAI, mueve el kardex, entra al arqueo y marca la cotización como `facturada` (`factura_id`) dentro de la
  misma transacción. Si la cotización sigue vigente y el precio del catálogo subió, el sistema ajusta
  `descuento_centavos` al precargar para mantener el neto cotizado.

## Consola de super admin (9 de diciembre de 2026)
- El super usuario es un usuario plataforma (`usuarios.plataforma`): en producción, el correo de Jorge. Se crea con
  `plataforma:crear_usuario`, que pide la contraseña por la terminal.
- **Panel de ingresos de Jorge**, no de las ventas de los clientes: MRR en USD, lo cobrado en el mes y el año
  (suscripciones en USD e implementaciones en lempiras, por separado) y lo que falta cobrar de implementaciones.
- **Por cliente:** tiendas, usuarios, plan y módulos, suscripción con sus pagos e implementación con sus abonos.
  "Entrar como soporte" llegó el 12 de diciembre (sección siguiente).
- **Implementación:** monto pactado en lempiras (`suscripciones.implementacion_centavos`) con abonos
  (`pagos_implementacion`); un pago único es un abono por el total. Un abono no puede pasar del saldo.
- El bloqueo por vencimiento, el correo con Resend y "entrar como soporte" quedan para después del 13 de diciembre.

## Entrar como soporte (12 de diciembre de 2026)
- Desde la ficha de una empresa en la consola, el usuario plataforma presiona **"Entrar como soporte"** y escribe el
  **motivo** (obligatorio). Entra como **admin de todas las tiendas** durante **1 hora** (`AccesoSoporte::DURACION`).
- **A su nombre:** no se hace pasar por un usuario del cliente. `Current.usuario` sigue siendo él, así que ventas,
  facturas, turnos de caja y cambios quedan con su `usuario_id`. La membresía de admin no se guarda: `EmpresaActiva` la
  arma en cada request mientras el acceso esté vigente. Si tiene una membresía real en la empresa, manda la real.
- **Franja de soporte** en el header con la hora de vencimiento y "Salir de soporte".
- **Termina** al salir, al cerrar sesión, al pasar la hora o si la empresa se desactiva; se anota `fin_at` (como máximo
  la hora de vencimiento). No se entra a una empresa desactivada.
- **Bitácora:** cada acceso queda en `accesos_soporte` (quién, motivo, IP, inicio y fin); la ficha muestra los últimos 10.
- Sin aviso por correo a los admins de la empresa por ahora.

## Correo con Resend (9 de diciembre de 2026)
- **Proveedor:** Resend por SMTP, sin gem. Remitente `no-responder@corporativo504.com`; el dominio se verifica con
  DKIM, SPF (subdominio `send`) y DMARC en Namecheap. La API key va en `kamal.env` (`RESEND_API_KEY`).
- **Invitación propia** en lugar del enlace de "¿Olvidó su contraseña?" (que vence en 15 minutos): el enlace vale
  **72 horas** y deja de servir en cuanto la persona crea su contraseña. Una cuenta sin contraseña creada sale como
  **"Pendiente"** (`usuarios.clave_creada_at` vacío) y se le puede reenviar la invitación, como máximo cada 5 minutos.
- **Avisos de suscripción** a los admins de la empresa a 7, 3, 1 y 0 días del vencimiento y el primer día vencida,
  sin repetir (`suscripciones.ultimo_aviso`). No mencionan bloqueo, porque todavía no existe.
- **Resumen diario para la plataforma** (Jorge): lo que requiere atención, lo cobrado ayer y los correos que no
  salieron. Solo se manda si hay algo que reportar.
- Todo antes de la prueba de la llantera (12 y 13 de diciembre). Plan B si Resend no está listo: crear las cuentas
  con `plataforma:crear_usuario`.


## Cuentas demo en producción (13 de diciembre de 2026)
- **Para qué:** que un prospecto pruebe la app real en `app.corporativo504.com` con todo encendido, sin servidor aparte. La primera es una clínica dental.
- **Única vía:** `bin/kamal app exec -i "bin/rails demo:clinica EMAIL=... NOMBRE='...'"` (`lib/tasks/demo.rake`). No es migración ni seed: corre una vez, solo donde se pide, y no deja datos del prospecto en el repo público.
- **Qué crea:** "Clínica Dental (demo)" con RTN `00000000000504`, una tienda en plan Total, el catálogo dental, una compra, un consumo y 6 facturas de muestra (`Demo::ClinicaDental`, la misma clase que usa `db/seeds/clinica_dental.rb`).
- **Llantera (19 de diciembre de 2026):** `bin/rails demo:llantera EMAIL=... NOMBRE='...'` crea "Llantera (demo)" con RTN `00000000000505` y **dos tiendas** en plan Total (para los reportes por tienda): llantas con medida, condición y etiqueta QR, proveedores, una compra, ventas en las dos tiendas, caja chica y un conteo aplicado (`Demo::Llantera`, la misma clase que usa `db/seeds/llantera.rb`). Mismas reglas que la clínica; lo común está en `Demo::CuentaDePrueba`. Un correo que ya es admin de una cuenta demo no se reusa para la otra.
- **Sin valor fiscal a simple vista:** el CAI de la caja es el texto `DEMO-SIN-VALOR-FISCAL` (01 y 06), así cada factura impresa lo dice.
- **Un solo usuario, admin**, con la contraseña que escribe quien corre la tarea (no queda en el comando, el repo ni los logs). No se manda correo. El correo de la cuenta es de un dominio `.test` (no entrega), para que "¿Olvidó su contraseña?" nunca le escriba a un extraño; si se olvida la clave, se vuelve a correr la tarea.
- **Se apaga** desactivando la empresa en la consola plataforma.

## Modo demo apagado por defecto (13 de diciembre de 2026) — reemplazada el 22 de diciembre de 2026
- ~~El modo demo de la caja ("¿Es una venta demo?" al cobrar) va **apagado** en todas las tiendas. Solo la consola plataforma lo enciende, tienda por tienda.~~ Ya no existe: ver la sección siguiente.

## Se quita el modo demo de la caja (22 de diciembre de 2026)
- **Qué se quitó:** la pregunta "¿Es una venta demo?" al cobrar, el ticket de entrenamiento (`/pos/cajas/:id/demo`) y el módulo `demo` de la consola plataforma. COBRAR emite la factura directo, en todas las tiendas.
- **Por qué:** lo pidió el cliente de la llantera. Confundía a los cajeros en cada cobro, y el ticket de entrenamiento salía con el CAI y el rango reales de la caja sin quedar registrado: en papel no se distinguía de una factura válida.
- **Datos viejos:** las tiendas que tenían `{"demo" => true}` en `tiendas.modulos` conservan la llave, pero nada la lee (no hace falta migración).
- **Para practicar** se usa una cuenta demo (sección "Cuentas demo en producción"), cuyo CAI dice `DEMO-SIN-VALOR-FISCAL`.

## Límite de descuento por ganancia con autorización por PIN (22 de diciembre de 2026)
- **Regla (la pidió el cliente de la llantera):** el admin pone en Administración → Descuentos un porcentaje de la ganancia (`empresas.descuento_libre_pct`). En cada línea, cualquiera que vende puede descontar sin autorización hasta ese porcentaje de la ganancia de la línea. Más que eso lo autoriza un administrador o supervisor: si él mismo cobra, sin más; si cobra un cajero, el autorizador escoge su nombre en la caja y escribe su PIN. Con autorización se puede vender incluso bajo costo, pero cada unidad queda en **por lo menos L 1.00** (nunca gratis).
- **Ganancia sin ISV:** precio sin ISV (el precio del catálogo lleva ISV) menos el costo (costo promedio del producto; en un servicio, el costo de su receta). El límite se convierte de vuelta a lempiras con ISV, que es como el cajero escribe el descuento. Ejemplo al 50 %: costo L 100.00, precio L 180.00 con ISV 15 % → precio sin ISV L 156.52, ganancia L 56.52 → sin autorización hasta L 32.49. La fórmula está en un solo lugar: `Ventas::LimiteDescuento`.
- **Apagada por omisión** (`NULL`): encenderla para todas las empresas a la vez cambiaría el cobro de un día para otro sin que nadie tuviera PIN. Apagada, el descuento va de 0 al valor de la línea, como antes.
- **PIN:** cada admin o supervisor pone el suyo (4 a 6 dígitos, cifrado) en "Mi PIN de autorización", con su contraseña. Cinco intentos fallidos lo bloquean 15 minutos. Solo cuenta un admin o supervisor activo de la empresa, con todas las tiendas o con la de la caja.
- **Registro:** la factura es un documento fiscal que no cambia después de emitida, así que quién autorizó va en `autorizaciones_descuento` (una por factura) y se ve en el detalle de la factura, no en la impresa.
- **Cotizaciones:** al guardarlas no se revisa el límite; se revisa al cobrarlas en caja.

## Recibo sin CAI convertible a factura (22 de diciembre de 2026)
- **Decisión del dueño ("recibo sin restricción"):** en la caja, además de COBRAR, el botón **Recibo (sin CAI)** cobra la venta (efectivo, tarjeta o transferencia; a crédito no) y descuenta el inventario como una venta, pero no emite factura. El cliente se lleva la mercadería con un recibo impreso que dice **"RECIBO — NO ES FACTURA, sin validez fiscal"**. No hay plazo para facturarlo.
- **Aviso fiscal:** el Reglamento del Régimen de Facturación pide entregar la factura al momento de la venta. El recibo es un comprobante interno; el dueño debe confirmar con su contador en qué casos usarlo y cuándo facturar. Mientras tanto, el panel y el cierre diario avisan los **recibos pendientes de facturar** (cantidad y monto) para que no se olviden, y la lista **POS → Recibos** los filtra por estado.
- **Numeración:** correlativo propio **por caja**, sin huecos (`R-<establecimiento>-<punto>-<8 dígitos>`, p. ej. `R-000-001-00000001`), distinto del número del SAR. Por caja como la serie del SAR por punto de emisión: cada caja imprime su secuencia y dos cajas no compiten por el mismo número.
- **Un recibo = una factura:** "Facturar recibo" emite una factura 01 con CAI en una caja abierta de la misma tienda, con exactamente las líneas del recibo (descripción, cantidad, precio, descuento, tarifa y costo de ese momento, no los del catálogo de hoy). Se puede poner el RTN o la identidad del cliente al facturar. No vuelve a descontar inventario ni a cobrar.
- **Dinero y cuadre:** el dinero cuenta una sola vez, en el turno donde se cobró el recibo (`v_cierre_sesion` suma los recibos del turno). La factura que sale del recibo lleva un pago con la misma forma, para los reportes fiscales por forma de pago, pero el cuadre de caja no lo cuenta. Los reportes fiscales (cierre, SAR) cuentan la factura en la fecha en que se emite; el recibo no entra en ellos.
- **Anular:** un recibo pendiente lo anula un admin o supervisor, con motivo: el inventario vuelve a la bodega y el recibo deja de contar en el cuadre de su turno (como una factura anulada). Anular la **factura** que salió de un recibo no mueve inventario: el recibo vuelve a pendiente para facturarlo otra vez (p. ej. con el RTN correcto). Una nota de crédito sobre esa factura funciona igual que siempre.
- **Descuentos:** el recibo aplica el mismo límite de descuento con autorización por PIN; al facturarlo, la factura queda con la misma autorización.


## Módulo de contabilidad (23 de diciembre de 2026)
- **Qué es:** contabilidad de partida doble conforme a la ley hondureña: Código de Comercio Art. 430 (Libro Diario, Mayor e Inventarios y Balances), Art. 434 (asientos en orden de fecha, sin blancos ni raspaduras: una partida contabilizada no se edita; se corrige con una partida de reversión), Art. 436 (balance y estado de resultados anuales), Art. 32 (reserva legal); Código Tributario (Decreto 170-2016) Art. 64 (NIIF, asientos a más tardar 30 días después del hecho) y conservación de 5 años; NIIF para PYMES (JUNTEC). Plan por fases en el PR de cada fase.
- **Por empresa, no por tienda:** los libros son uno por RTN. Lo activa el súper admin en la consola (pestaña Contabilidad de la empresa) con la **fecha de inicio**: el primer día de un mes, no futuro. Puede ser un mes pasado: se contabiliza todo lo ocurrido desde entonces sobre una partida de apertura con los saldos iniciales. La fecha no cambia una vez puesta.
- **Pausar** deja los libros en solo lectura; nunca se borra nada. Activar, pausar y reanudar quedan en la bitácora de la plataforma (`bitacora_plataforma`).
- **Rol contador:** solo existe en empresas con el módulo y ve todas las tiendas. Ver la tabla de permisos.
- **Que todo cuadre:** cada partida cuadra (debe = haber) o no se contabiliza, y lo garantiza la base de datos además del código. La contabilidad lee lo que el POS ya guardó y nunca escribe dentro de una venta: si falla, la caja sigue cobrando y el error se ve en el panel de contabilidad.
- **Factura que salió de un recibo:** su pago lleva `pagos.recibo_id`, permanente aunque el recibo vuelva a pendiente, para que la contabilidad sepa que esa factura no trajo dinero nuevo.
- **Catálogo:** plantilla PYME hondureña (1 Activo, 2 Pasivo, 3 Patrimonio, 4 Ingresos, 5 Costos, 6 Gastos) que cada empresa puede ampliar y renombrar; ninguna ley fija los códigos. Las partidas automáticas buscan sus cuentas por **cuenta de enlace** (caja, ventas 15 %, ISV por pagar...), así la empresa puede apuntarlas a otras cuentas.
- **Número de partida:** correlativo sin huecos por empresa y ejercicio, asignado al cerrar el mes en orden de fecha; antes de cerrar, la partida es "Provisional". Así el Diario queda en orden de fecha aunque una partida llegue tarde.
- **Mes cerrado:** nada se contabiliza en él. Lo que llega tarde (p. ej. una anulación de una factura de un mes cerrado) va al primer día del siguiente mes abierto, marcado "extemporánea" con su fecha real.
- **Partidas automáticas (fase 2):** un **barrido** (cada 5 minutos, al activar y con el botón "Contabilizar ahora") contabiliza lo que el POS guardó y aún no tiene partida: facturas, notas de crédito y sus anulaciones, recibos (emitidos, facturados y anulados), faltantes y sobrantes del cierre de caja, entradas y salidas de caja, caja chica (fondo, gastos por categoría, reposiciones, ajustes), compras, consumo interno, conteos y los demás movimientos del kardex (ajustes, traslados entre tiendas, cargas de inventario). Es idempotente; un documento que falla queda anotado con su error, se reintenta en cada barrido y no deja cerrar el mes. Lo anterior a la fecha de inicio no se contabiliza (va en la apertura).
- **Cobro:** efectivo → Caja; tarjeta → Tarjetas por liquidar (hasta que el banco deposite, fase 4); transferencia → Bancos; crédito → Clientes. Las ventas van por tasa (15 %, 18 %, exentas, exoneradas) netas de descuento y el ISV a ISV por pagar 15 % / 18 %.
- **Inventario y costo de venta salen del kardex:** cada movimiento vale cantidad × su costo (redondeo una vez por movimiento) y queda ligado a una sola partida (`partidas_kardex`). El Mayor de Inventario por tienda es exacto contra el kardex. La diferencia con el valor a costo promedio (anulaciones y conteos entran al costo de su día; una compra con existencia negativa reinicia el promedio) se muestra como aviso y la ajusta el cierre de mes (Ajuste de valuación).
- **Recibo:** el ingreso y el costo se reconocen al entregar (recibo emitido) en "Ventas con recibo por facturar" e "ISV de recibos por facturar"; al facturarlo solo se reclasifica a las ventas e ISV fiscales, sin dinero nuevo. Así Ventas e ISV por pagar dan exacto lo del SAR. Anular la factura de un recibo lo devuelve a "por facturar".
- **Caja por turno:** cada partida con efectivo lleva la sesión de caja; la caja del turno en libros = efectivo contado − fondo inicial. Una anulación después del cierre del turno no entra en ese turno (su cuadre guardado no cambia). El fondo inicial y el efectivo que se retira al cerrar no se registran todavía (bancos y depósitos, fase 4). Una entrada o salida de caja sin documento va a "Efectivo por clasificar" para que el contador la reclasifique.
- **Caja chica:** con la contabilidad activa el fondo no se edita a mano; se cambia con un ajuste o una reposición, que sí llevan partida.
- **Apertura:** un borrador que el sistema calcula (inventario de cada tienda = kardex antes del inicio; caja chica; recibos pendientes al inicio) y el contador completa (caja, bancos, activos, préstamos, capital). La diferencia va a "Ajustes de apertura". Sin la apertura contabilizada el primer mes no se cierra.
- **Cierre de mes:** solo un mes ya terminado y después del anterior. Corre el barrido y exige que no queden pendientes, errores ni borradores del mes y que todo cuadre (ventas e ISV contra facturas emitidas − anuladas − notas de crédito del mes, inventario contra kardex, caja de cada turno, caja chica, recibos por facturar, partida doble). Después contabiliza el ajuste de valuación, numera las partidas del mes y guarda el cuadre. Solo el admin reabre, con motivo, y solo el último mes cerrado; lo ya numerado no cambia.
- **Estados financieros (fase 3):** Estado de Resultados (período, período anterior —el mes anterior si el rango es un mes completo— y acumulado del año; no cuenta la partida de cierre), Balance General a una fecha (Activo = Pasivo + Patrimonio + resultado del ejercicio aún no cerrado) y Libro de Inventarios y Balances (Art. 430: inventario valorizado de cada tienda a costo promedio en la fecha de corte, el Balance y el Estado de Resultados del ejercicio). HTML, Excel y PDF; el Estado de Resultados también por tienda.
- **Cierre del ejercicio (año calendario):** lo hace el cierre de diciembre, después del ajuste de valuación y antes de numerar: una partida de cierre del 31 de diciembre deja las cuentas 4, 5 y 6 (por tienda) en cero contra Resultado del ejercicio. Ya cerrado el mes, quedan en borrador del 1 de enero el traslado de Resultado del ejercicio a Utilidades acumuladas y la **reserva legal** sugerida (Art. 32: 5 % de la utilidad neta hasta que la reserva llegue al 20 % del capital social); el contador los revisa y contabiliza (enero no cierra con borradores). Reabrir diciembre y cerrarlo de nuevo cierra lo que faltó y recalcula esos borradores si siguen en borrador.
- **Bancos (fase 4, 24 de diciembre de 2026):** cada cuenta bancaria es una subcuenta de Bancos (la primera usa "Bancos - cuenta principal", donde ya iban los cobros por transferencia); "recibe transferencias" apunta ahí el enlace `banco`. Los movimientos que no vienen del POS (depósito del efectivo de la caja, liquidación de tarjetas con su comisión, transferencias recibidas, abonos, cargos y retiros) se contabilizan al registrarlos, no se borran y se anulan con una partida espejo. El depósito desde un turno abierto deja también la salida de la gaveta, así cuadra el turno. La conciliación compara el estado de cuenta con los libros menos lo que está en tránsito y se cierra solo si cuadra. En el cuadre del mes, tarjetas por liquidar (cobros con tarjeta − liquidaciones) y las cuentas sin conciliar al fin del mes son avisos: no detienen el cierre.
- **Proveedores, compras con ISV y gastos operativos (fase 5, 24 de diciembre de 2026):** el contador registra el documento del proveedor (factura con CAI, recibo, planilla u otro). Solo la factura con CAI lleva ISV y da crédito fiscal; el ISV se valida contra la tasa × base con tolerancia de L 1.00 por el redondeo del proveedor. Un gasto (agua, luz, alquiler, internet, salarios... por categoría) va a la cuenta de su categoría; una factura de compra cubre compras que el bodeguero ya registró (su costo va sin ISV): pasa "compras recibidas por facturar" a Proveedores con el ISV crédito fiscal, y la diferencia entre la base y lo recibido va a Ajuste de valuación. Al contado lleva su pago en el mismo paso (banco, caja con la salida de la gaveta si es de un turno, o caja chica con su gasto); al crédito queda en cuentas por pagar con su antigüedad por vencimiento. Lo que se debía antes del inicio se registra como saldo inicial (contra Ajustes de apertura, no se repite en la partida de apertura). Los documentos y pagos no se modifican: se anulan con partida espejo (un documento solo sin pagos; un pago solo si fue por banco). El borrador del ISV del mes (formulario 201) es débito fiscal (facturas − anuladas − notas de crédito del mes) − crédito fiscal − saldo a favor del mes anterior; guardado como presentado queda fijo y su saldo a favor pasa al mes siguiente. El cuadre exige que Proveedores y Compras por facturar den lo mismo que sus auxiliares (errores: detienen el cierre).
- **Cuentas por cobrar (fase 6, 24 de diciembre de 2026):** el barrido crea una cuenta por cobrar por cada factura al crédito desde el inicio (vence a 30 días); lo que se debía al inicio lo registra el contador como saldo inicial (contra Ajustes de apertura, no se repite en la partida de apertura). Saldo = monto − abonos − notas de crédito al crédito − la factura anulada; un saldo negativo es un saldo a favor del cliente (se muestra; reclasificarlo a Anticipos de clientes es una partida manual). Los abonos se cobran por caja (con la entrada a la gaveta si es de un turno abierto) o banco, los registra admin, supervisor (en sus tiendas) o contador, y no se modifican: solo el de banco se anula con partida espejo. Antigüedad por días desde la fecha (0–30, 31–60, 61–90, más de 90). El Libro de Ventas del mes usa los mismos datos que el archivo del SAR (Art. 53). El cuadre exige Clientes = auxiliar de cuentas por cobrar (error).
- **A validar con el contador del piloto:** el tratamiento contable del recibo, el formato del borrador de la declaración ISV 201 y de la DMC, si el Diario resumido por día cumple el Art. 430 y la autorización de libros electrónicos.

## Reporte administrativo (23 de diciembre de 2026)
- **Dónde:** pestaña **Administrativo** del módulo de Reportes (`/reportes/administrativo`), no en contabilidad: sirve a
  toda empresa con el módulo de reportes, tenga o no contabilidad. Diario, semanal o mensual, por tienda y por categoría
  de producto; Excel y PDF.
- **Quién lo ve:** admin y contador (`ver_utilidad`). El supervisor ve ventas pero no costos, utilidad ni margen.
- **Qué es venta:** facturas 01 emitidas y recibos sin CAI no anulados, en la fecha en que se emitieron. La factura que
  sale de un recibo no cuenta otra vez (la venta contó con el recibo). Las notas de crédito restan venta, costo y
  descuento, en su fecha y al vendedor de la factura original. Lo anulado no cuenta. Por eso puede diferir del cierre
  (que es fiscal: solo facturas) en los recibos pendientes o facturados en otro periodo.
- **Montos sin ISV:** venta = base de cada documento (subtotales por tarifa) repartida entre sus líneas en proporción a su
  total, con el residuo a las de mayor fracción, así por día, producto, categoría y vendedor suman exacto el total. Costo
  = costo unitario guardado al vender × cantidad (en servicios, el de los insumos de su receta). Descuento = el de la línea
  llevado a base. Margen = utilidad / venta.
- **Secciones:** resumen (ventas, costo, utilidad bruta y margen, gastos de caja chica, utilidad después de gastos), por
  día, por categoría, por vendedor (ventas, descuentos, utilidad y margen), por producto (del que más deja al que menos),
  descuentos (total, cuántos pasaron del límite con PIN, quién autorizó y qué parte de la ganancia se fue en descuentos),
  gastos de caja chica por categoría y la alerta de **líneas vendidas bajo costo** con su pérdida y quién autorizó.
- **Fuera:** cuentas por cobrar, valor del inventario e impuestos por pagar (son de contabilidad e inventario). Con una
  categoría escogida, los gastos de caja chica son los de toda la tienda (no tienen categoría de producto).
