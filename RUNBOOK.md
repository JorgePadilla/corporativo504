# RUNBOOK — operación de producción

App: `https://app.corporativo504.com`. Un droplet de DigitalOcean (2 GB, Nueva York `nyc3`: en Atlanta no hay ese tamaño) con Kamal 2. SQLite vive en el
volumen `corporativo504_storage`. Respaldos fuera de DO: Litestream continuo a Cloudflare R2, y cada noche
(`RespaldoNocturnoJob`) las bases y los archivos subidos van a Backblaze B2.

Regla: nada se configura a mano en el servidor. Todo cambio pasa primero por el repositorio.

## Ventana de mantenimiento

- Domingos de 6:00 a 9:00 a. m., hora de Honduras. Se avisa al cliente con 48 horas.
- No hay mantenimiento en los 2 últimos ni en los 2 primeros días del mes, ni del 15 de diciembre al 5 de enero.
- Los `kamal deploy` normales no cortan el servicio y se hacen en cualquier momento, con `bin/qa` en verde.
- Cortan el servicio: el cambio de servidor, las restauraciones, el resize y los reinicios por parche.

## Secretos

`.kamal/secrets` no va al repositorio. Toma `RAILS_MASTER_KEY` de `config/master.key` y el resto de
`~/.config/corporativo504/kamal.env` con `bin/kamal-secreto`. Ese archivo tiene permisos `600` y está fuera del repo:

```
KAMAL_REGISTRY_PASSWORD=      # GitHub: token clásico con write:packages
LITESTREAM_ACCESS_KEY_ID=     # Cloudflare R2: API token del bucket (Object Read & Write)
LITESTREAM_SECRET_ACCESS_KEY=
LITESTREAM_REPLICA_BUCKET=corporativo504-backups
LITESTREAM_REPLICA_ENDPOINT=https://<account_id>.r2.cloudflarestorage.com
RESPALDO2_KEY_ID=             # Backblaze B2: application key solo para el bucket
RESPALDO2_SECRET=
RESPALDO2_BUCKET=corporativo504-respaldos
RESPALDO2_ENDPOINT=https://s3.<region>.backblazeb2.com
RESPALDO2_REGION=<region>     # ej. us-east-005
RESEND_API_KEY=               # Resend: API key de solo envío, limitada al dominio corporativo504.com
```

Para comprobar que Kamal los lee todos: `bin/kamal secrets print`. Imprime los valores, así que úsalo solo en tu terminal.

## Primer despliegue

1. **Droplet, IP y firewall**, con `doctl` autenticado en el team **Jorge Padilla** (`--context jorge`; el `default` es de un cliente). Comprobar con `doctl account get --context jorge`:
   ```
   doctl compute ssh-key list                     # id de tu llave
   doctl compute droplet create corporativo504-1 --region nyc3 --size s-1vcpu-2gb \
     --image ubuntu-24-04-x64 --ssh-keys <ID> --enable-monitoring --tag-name corporativo504 --wait
   doctl compute reserved-ip create --droplet-id <DROPLET_ID>
   doctl compute firewall create --name corporativo504 --tag-names corporativo504 \
     --inbound-rules "protocol:tcp,ports:22,address:0.0.0.0/0,address:::/0 protocol:tcp,ports:80,address:0.0.0.0/0,address:::/0 protocol:tcp,ports:443,address:0.0.0.0/0,address:::/0" \
     --outbound-rules "protocol:tcp,ports:all,address:0.0.0.0/0,address:::/0 protocol:udp,ports:all,address:0.0.0.0/0,address:::/0 protocol:icmp,address:0.0.0.0/0,address:::/0"
   ```
2. `bin/provision <RESERVED_IP>`.
3. **DNS en Namecheap:** registros A `app`, `@` y `www` → Reserved IP, TTL automático. Esperar a que
   `dig +short app.corporativo504.com` (y los otros dos) devuelva la IP. Si no, Let's Encrypt falla.
   La raíz y `www` redirigen a `app` (`Middleware::DominioCanonico`) hasta que exista la página de ventas.
4. Poner la Reserved IP en `config/deploy.yml` (`servers.web`), por PR.
5. `bin/kamal setup`. Instala Docker, sube la imagen a ghcr.io, arranca kamal-proxy con SSL y la app.
   `db:prepare` crea las bases vacías. En producción los seeds no cargan datos demo.
6. Usuario plataforma real:
   `bin/kamal app exec -i "bin/rails plataforma:crear_usuario EMAIL=... NOMBRE='...'"`.
   Pide la contraseña sin mostrarla. Correrlo en tu terminal, no con `!` en Claude.
7. Verificar:
   - `curl -I https://app.corporativo504.com/up` devuelve 200.
   - Entrar con el usuario plataforma.
   - Litestream replica: `bin/kamal app exec "bin/rails litestream:databases"` y
     `bin/kamal app exec "bin/rails litestream:status -- -database=storage/production.sqlite3"` y `litestream:ltx`.
   - Respaldo nocturno a mano: `bin/kamal app exec "bin/rails runner RespaldoNocturnoJob.perform_now"`,
     y ver que existan los 3 archivos en `diario/<fecha>/` del bucket de B2.
8. **Simulacro de restauración** (antes de meter datos reales de un cliente). Ver abajo.

## Simulacro de restauración (una vez al mes; anotar la fecha)

Se restaura en un contenedor aparte, **sin tocar el volumen de producción**:

```
bin/kamal app exec "bin/rails litestream:restore -- -database=storage/production.sqlite3 -o=/rails/tmp/restaurada.sqlite3"
bin/kamal app exec "sqlite3 /rails/tmp/restaurada.sqlite3 'PRAGMA integrity_check; SELECT COUNT(*) FROM facturas; SELECT MAX(id) FROM facturas;'"
bin/kamal app exec "sqlite3 storage/production.sqlite3 'SELECT COUNT(*) FROM facturas; SELECT MAX(id) FROM facturas;'"
bin/kamal app exec "rm /rails/tmp/restaurada.sqlite3"
```

Los conteos deben coincidir. Si hubo ventas entre un comando y otro, la restaurada puede ir unos segundos atrás.
También se prueba el respaldo de B2: bajar `diario/<fecha>/production.sqlite3.gz`, `gunzip` y `PRAGMA integrity_check`.

| Fecha | Quién | Litestream (R2) | Nocturno (B2) | Notas |
|---|---|---|---|---|
| | | | | |

## Cambio planeado de servidor (una vez al año, en la ventana del domingo)

1. Crear el droplet nuevo en el mismo datacenter, con el tag `corporativo504`, y correr `bin/provision IP_NUEVA`.
2. Correr `bin/kamal server bootstrap -h IP_NUEVA`. Instala Docker sin arrancar la app.
3. Detener la app vieja: `bin/kamal app stop -h IP_VIEJA`.
4. En el servidor viejo, dentro de `/var/lib/docker/volumes/corporativo504_storage/_data`:
   `sqlite3 production.sqlite3 "PRAGMA wal_checkpoint(TRUNCATE);"` (y lo mismo con `production_queue.sqlite3`).
5. En el nuevo: `docker volume create corporativo504_storage`. Copiar con `rsync` las bases y las carpetas de archivos
   (todo `_data` salvo `production_cache*` y `production_cable*`) a la misma ruta, con dueño `1000:1000`.
6. Cambiar la IP en `config/deploy.yml` y correr `bin/kamal deploy`.
7. Mover la Reserved IP al droplet nuevo.
8. Verificar que coincidan la última factura, la cantidad de productos y el último cierre de caja.
9. Dejar el droplet viejo apagado 7 días antes de destruirlo.

## Desastre (el servidor murió)

1. Droplet nuevo (como en el primer despliegue), `bin/provision` y `bin/kamal server bootstrap -h IP_NUEVA`.
2. `bin/kamal build push`.
3. Restaurar desde R2 **antes** de arrancar la app:
   `bin/kamal app exec -h IP_NUEVA "bin/rails litestream:restore -- -database=storage/production.sqlite3"`.
   Igual con `production_queue.sqlite3`. Los archivos subidos salen del último `archivos.tar.gz` de B2.
4. `bin/kamal deploy`, mover la Reserved IP y verificar como en el paso 8 anterior.

Regla: la base se coloca en el servidor nuevo antes de que la app arranque ahí. Si la app arranca primero, crea una base
vacía, y Litestream podría respaldar esa base vacía encima de la buena.

## Correo

Los correos salen por **Resend** (SMTP `smtp.resend.com:587`, usuario `resend`, contraseña `RESEND_API_KEY`) desde
`no-responder@corporativo504.com`. Salen en segundo plano (Solid Queue): una falla pasajera se reintenta sola hasta 5
veces (`config/initializers/correo.rb`); un rechazo permanente queda como job fallido y aparece en el resumen diario
de la plataforma. En desarrollo no sale nada: cada correo se guarda en `tmp/correos/` y se ven en `/rails/mailers`.

**Alta del dominio (una vez):**
1. En Resend: *Domains → Add domain* `corporativo504.com`, región us-east-1.
2. En Namecheap (*Advanced DNS*), los registros que muestra Resend: el TXT de DKIM `resend._domainkey`, y en el
   subdominio `send` el MX y el TXT de SPF. Además un TXT `_dmarc` con `v=DMARC1; p=none;`. No tocan el correo
   que pudiera tener la raíz del dominio.
3. Esperar a que Resend diga *Verified*. Antes de eso solo deja mandar al correo de la cuenta de Resend.
4. *API Keys → Create*: permiso *Sending access*, dominio `corporativo504.com`. Va a `kamal.env` como
   `RESEND_API_KEY=` (nunca al repo ni a un chat) y a `.kamal/secrets` como
   `RESEND_API_KEY=$(bin/kamal-secreto RESEND_API_KEY)`. Después, `kamal deploy`.

**Comprobar:** pedir "¿Olvidó su contraseña?" con un correo propio y ver el envío en *Resend → Emails*
(Delivered). Si cae en spam, revisar que DKIM y SPF digan *Verified*.

**Un correo que no salió:**
`bin/kamal app exec --reuse 'bin/rails runner "p SolidQueue::FailedExecution.joins(:job).where(solid_queue_jobs: { class_name: %q(ActionMailer::MailDeliveryJob) }).count"'`.
Para una invitación, lo normal es "Reenviar invitación" desde la lista de usuarios: el enlace viejo sigue sirviendo
hasta que venza. El usuario plataforma no depende del correo: se crea con `plataforma:crear_usuario`.
