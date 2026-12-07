#!/usr/bin/env bash
# Instancia aparte para grabar un video demo (script/video/demo_*.rb): base limpia con los seeds y el demo escogido,
# y el servidor en primer plano en el puerto 3005. No toca storage/development.sqlite3 ni el servidor de bin/dev.
#
#   script/video/servidor_demo.sh                       # clínica dental: base en tmp/video/demo.sqlite3, puerto 3005
#   DEMO_SEED=llantera script/video/servidor_demo.sh    # llantera (db/seeds/llantera.rb)
#   DEMO_DB=/ruta/demo.sqlite3 DEMO_PORT=3005 script/video/servidor_demo.sh
set -euo pipefail
cd "$(dirname "$0")/../.."

DEMO_DB="${DEMO_DB:-$PWD/tmp/video/demo.sqlite3}"
DEMO_PORT="${DEMO_PORT:-3005}"
DEMO_SEED="${DEMO_SEED:-clinica_dental}"
[[ -f "db/seeds/$DEMO_SEED.rb" ]] || { echo "No existe db/seeds/$DEMO_SEED.rb" >&2; exit 1; }
PID_FILE="$(dirname "$DEMO_DB")/servidor_demo.pid"
mkdir -p "$(dirname "$DEMO_DB")"

# Si quedó un servidor de una grabación anterior, se detiene solo ese (por su pid, nunca por nombre).
if [[ -f "$PID_FILE" ]]; then
  kill "$(cat "$PID_FILE")" 2>/dev/null || true
  sleep 1
fi

export DATABASE_URL="sqlite3:$DEMO_DB"
rm -f "$DEMO_DB" "$DEMO_DB-wal" "$DEMO_DB-shm"
bin/rails db:prepare
bin/rails db:seed
bin/rails runner "db/seeds/$DEMO_SEED.rb"
[[ -f app/assets/builds/tailwind.css ]] || bin/rails tailwindcss:build

exec bin/rails server -p "$DEMO_PORT" -P "$PID_FILE"
