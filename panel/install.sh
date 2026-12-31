#!/usr/bin/env bash
# Instalador RayoPanel v1.2.2 — no instala protocolos ni toca puertos.
set -eu
if [[ ${EUID:-$(id -u)} -ne 0 ]]; then echo "Ejecuta como root: sudo bash install.sh"; exit 1; fi
SRC="$(cd "$(dirname "$0")" && pwd)"
BASE=/opt/rayopanel
mkdir -p "$BASE/backups"
chmod 700 "$BASE"
if [[ -f /usr/local/bin/panel ]]; then
  cp -a /usr/local/bin/panel "$BASE/backups/panel-anterior-$(date +%Y%m%d-%H%M%S)" || true
fi
install -m 700 "$SRC/panel" /usr/local/bin/panel
touch "$BASE/accounts.tsv"; chmod 600 "$BASE/accounts.tsv"
cat > /etc/cron.d/rayopanel <<'CRON'
15 3 * * * root /usr/local/bin/panel --check-expired >/var/log/rayopanel.log 2>&1
CRON
chmod 644 /etc/cron.d/rayopanel
echo "RayoPanel 1.0 instalado."
echo "Ábrelo con: panel"
echo "Datos y respaldos: $BASE (permisos restringidos)"
echo "No se instalaron protocolos ni se cambiaron puertos."
