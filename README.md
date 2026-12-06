# corporativo504

Punto de venta SaaS para negocios pequeños de Honduras: facturación con CAI del SAR (gem `invoicehn`),
caja con apertura y cierre, inventario y kardex por bodega, usuarios con roles y reportes.

- Ruby 4.0.10 (`.ruby-version`, `.tool-versions`) · Rails 8.1 · SQLite (WAL) · Hotwire · Tailwind + Flowbite.
- Especificación: `docs/PLAN.md`. Decisiones: `docs/DECISIONES.md`. Requisitos SAR: `docs/SAR.md`.
- Reglas para quien programa (personas o agentes): `CLAUDE.md` y `docs/CONTRATOS.md`.

## Arrancar en local

```
asdf install            # Ruby 4.0.10
bin/setup               # gems, base de datos y seeds
bin/dev                 # http://localhost:3000
```

## QA

```
bin/qa                  # linter, seguridad, zeitwerk, todas las pruebas, criterios de aprobación y salidas del tenant
bin/qa --final          # además: concurrencia del CAI, rendimiento y restauración de respaldo
```

CI de GitHub corre `bin/qa --final` con `QA_SIN_RENDIMIENTO=1`: concurrencia y respaldo en cada PR; las pruebas
de rendimiento (tiempos) solo en local, porque las máquinas de CI no dan tiempos confiables.

`.kamal/secrets` y `config/master.key` no se suben al repositorio.
