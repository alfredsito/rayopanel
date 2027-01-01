#!/usr/bin/env bash
# Instalador RayoPanel v1.0 (estructura modular) - no instala protocolos ni toca puertos.
set -eu
if [[ ${EUID:-$(id -u)} -ne 0 ]]; then echo "Ejecuta como root: sudo bash Install/install.sh"; exit 1; fi
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BASE=/opt/rayopanel
mkdir -p "$BASE/backups" "$BASE/modulos" "$BASE/protocolos"
chmod 700 "$BASE"
if [[ -f /usr/local/bin/panel ]]; then
  cp -a /usr/local/bin/panel "$BASE/backups/panel-anterior-$(date +%Y%m%d-%H%M%S)" || true
fi
install -m 700 "$ROOT/rayopanel" /usr/local/bin/panel
install -m 700 "$ROOT/Modulos/"*.sh "$BASE/modulos/"
install -m 700 "$ROOT/Protocolos/"*.sh "$BASE/protocolos/" 2>/dev/null || true
touch "$BASE/accounts.tsv"; chmod 600 "$BASE/accounts.tsv"
cat > /etc/cron.d/rayopanel <<'CRON'
15 3 * * * root /usr/local/bin/panel --check-expired >/var/log/rayopanel.log 2>&1
CRON
chmod 644 /etc/cron.d/rayopanel
echo "RayoPanel 1.0 instalado (modular)."
echo "Abrelo con: panel"
echo "Modulos: $BASE/modulos"
echo "Protocolos: bash $BASE/protocolos/install-protocolos.sh"
