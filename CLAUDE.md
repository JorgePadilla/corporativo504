# CLAUDE.md — POS / Inventario / Facturación SAR (Corporativo 504)

Eres el desarrollador de este proyecto. Lee esto completo antes de escribir código.

## Qué es

SaaS de punto de venta para negocios pequeños de Honduras (pulperías, tiendas, ferreterías, farmacias):
facturación con CAI del SAR, caja con apertura y cierre, inventario y kardex por bodega,
usuarios con roles, y reportes de cierre diario, semanal y mensual.

- Dueño: Jorge Padilla (TAPHN), desarrollador Rails. Habla español; responde en español.
- Dominio comprado: `corporativo504.com` (registrador y DNS en Namecheap).
  App en `app.corporativo504.com`; la raíz y `www` redirigen a la app hasta que exista la página de ventas.
- Nombre comercial: **sin decidir** (candidatos: "Corporativo 504", "Imperio POS").
  El código usa el nombre técnico `corporativo504` y el nombre visible sale de `APP_NAME`.
- Ruby 4.0.10 y Rails 8.1 (`.ruby-version`). QA completo: `bin/qa` (y `bin/qa --final`).
- Trabajo en equipo de agentes: lee `docs/CONTRATOS.md` antes de tocar nada; dice qué archivos son de cada frente,
  las interfaces congeladas de la fundación (Kardex, Cantidad, lempiras, Periodo, Current, Permisos, EmpresaActiva,
  componentes, ayudantes de prueba) y cómo se piden cambios de esquema (PR `schema/*` del orquestador).

## Documentos (léelos en este orden)

1. `docs/PLAN.md` — la especificación: stack, fases, reglas de negocio, criterios de aprobación, deploy, respaldos y runbook.
2. `db/structure.sql` — **fuente de verdad del esquema** (generado por las migraciones; conserva vistas, índices
   parciales, CHECKs y COLLATE NOCASE). `db/schema_referencia_sqlite.sql` queda como referencia histórica:
   la fundación ya lo implementó como migraciones, con los cambios anotados en `docs/CONTRATOS.md`.
   `docs/CONTRATOS.md` — contratos de la fundación y qué es de cada frente.
3. `docs/bosquejos/*.dc.html` — bosquejos estilo Flowbite (Panel, Caja, Cierre, Inventario).
   Son plantillas de un lienzo de diseño (no abren solas en el navegador); úsalas como referencia
   de layout, textos y datos de ejemplo. **Los colores ya no son los de los bosquejos**: se usa la paleta
   "Vidrio Claro" (primario `#4F46E5`, ver `docs/DECISIONES.md`). El lienzo vivo está en
   https://claude.ai/artifact/XBiwr2aH2iazugA3KbRRko
4. `docs/DECISIONES.md` — decisiones de negocio y operación ya tomadas.
   `docs/SAR.md` — requisitos fiscales del SAR (investigación; lo pendiente de decidir está marcado).
5. `RUNBOOK.md` — operación de producción (Fase 2): secretos, primer despliegue, restauración y desastre.
   `config/deploy.yml`, `config/litestream.yml`, `app/jobs/respaldo_nocturno_job.rb` y `bin/provision` son de la Fase 2.

`db/schema_referencia_postgres.sql` es solo histórico; la base es SQLite.

## Reglas de trabajo

- Sigue las fases de `docs/PLAN.md` en orden. Jorge aprobó empezar la Fase 2 el 6 de diciembre de 2026; confirma con él antes de crear o borrar recursos que cuestan dinero en DigitalOcean, R2 o B2.
  DigitalOcean: siempre `doctl ... --context jorge` (team Jorge Padilla). El contexto `default` es el team de un cliente:
  antes de crear nada, `doctl account get --context jorge` debe decir `Jorge Padilla`.
- No agregues gems fuera de la tabla de stack sin preguntar.
- Dinero siempre en centavos `INTEGER`. Nunca float.
- Todo modelo de negocio con `acts_as_tenant :empresa`, incluidas las tablas hijas (`existencias`,
  `factura_items`, `pagos`, `movimientos_caja`): todas tienen su propio `empresa_id`.
  Excepciones: `Usuario` (global, un correo para todo el sistema), `Membresia` (se lee sin tenant para escoger empresa)
  y los datos de la plataforma (`Suscripcion`, `PagoSuscripcion`, `PagoImplementacion`, `AccesoSoporte`), que solo usa la consola plataforma.
  Cada feature lleva una prueba de aislamiento entre empresas.
- Cantidades en milésimas `INTEGER` (1.5 lb = 1500). Nunca float: `invoicehn` lo rechaza.
- Todo cálculo fiscal (ISV, correlativo, CAI, contenido de la factura) pasa por la gem `invoicehn`. Si le falta algo,
  se agrega a la gem (es de Jorge), no se reimplementa en la app.
- Estados vacíos y páginas de error usan las ilustraciones de Flowbite (ver `docs/DECISIONES.md`).
- Un criterio de aprobación se marca como cumplido solo cuando su prueba automatizada pasa.
- Corre `bin/rails test:all` antes de decir que algo está listo.
- Nunca subas secretos al repositorio (`.kamal/secrets`, `config/master.key`).
- Migraciones solo hacia adelante y compatibles con la versión anterior (deploys sin caída).
