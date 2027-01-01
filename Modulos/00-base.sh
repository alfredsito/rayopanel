#!/usr/bin/env bash
# RayoPanel v1.0 — Panel de control VPS ligero en Bash
# Interfaz aprobada por Alfred: azul oscuro, bordes naranjas, celeste/verde.
set -u

VERSION="1.0"
BASE="${RAYOPANEL_HOME:-/opt/rayopanel}"
DB="$BASE/accounts.tsv"
CONF="$BASE/rayopanel.conf"
BACKUP_DIR="$BASE/backups"
DEMO=0
[[ "${1:-}" == "--demo" ]] && DEMO=1

# Colores truecolor (con respaldo visual si la terminal no los soporta)
BG_HOME=$'\033[48;2;10;17;34m'; BG_CARD=$'[48;2;10;17;34m'
BG_HEAD=$'\033[48;2;13;31;45m'; BG_GREEN=$'\033[48;2;16;94;72m'
BG_PILL_G=$'[48;2;10;17;34m'; BG_PILL_C=$'[48;2;10;17;34m'
BG_CHIP=$'[48;2;10;17;34m'; BG_PILL_A=$'[48;2;10;17;34m'
R=$'\033[0m\033[48;2;10;17;34m'; B=$'\033[1m'
NAVY=$'\033[48;2;13;31;45m'
CYAN=$'\033[38;2;45;212;238m'
GREEN=$'\033[38;2;52;230;160m'
ORANGE=$'\033[38;2;251;146;60m'
VIOLET=$'\033[38;2;178;156;255m'
AMBER=$'\033[38;2;251;191;36m'
RED=$'\033[38;2;248;113;113m'
WHITE=$'\033[38;2;236;243;255m'
MUTED=$'\033[38;2;154;170;198m'
DARKTXT=$'\033[38;2;8;13;28m'

DOMAIN=""; TG_TOKEN=""; TG_CHAT=""; OPTIMIZE="off"; ONLINE_COUNTER="off"; AUTOSTART="off"
load_conf() {
  [[ -f "$CONF" ]] || return 0
  # Solo claves conocidas; el archivo es 600 y lo escribe el panel.
  while IFS='=' read -r k v; do
    case "$k" in
      DOMAIN) DOMAIN="$v" ;;
      TG_TOKEN) TG_TOKEN="$v" ;;
      TG_CHAT) TG_CHAT="$v" ;;
      OPTIMIZE) OPTIMIZE="$v" ;;
      ONLINE_COUNTER) ONLINE_COUNTER="$v" ;;
      AUTOSTART) AUTOSTART="$v" ;;
    esac
  done < "$CONF"
}
save_conf() {
  mkdir -p "$BASE" 2>/dev/null || return 1
  umask 077
  { printf 'DOMAIN=%s\n' "$DOMAIN"; printf 'TG_TOKEN=%s\n' "$TG_TOKEN"; printf 'TG_CHAT=%s\n' "$TG_CHAT"; printf 'OPTIMIZE=%s\n' "$OPTIMIZE"; printf 'ONLINE_COUNTER=%s\n' "$ONLINE_COUNTER"; printf 'AUTOSTART=%s\n' "$AUTOSTART"; } > "$CONF"
  chmod 600 "$CONF" 2>/dev/null || true
}
ensure_files() {
  mkdir -p "$BASE" "$BACKUP_DIR" 2>/dev/null || true
  [[ -f "$DB" ]] || { umask 077; : > "$DB" 2>/dev/null || true; }
  chmod 700 "$BASE" 2>/dev/null || true
  chmod 600 "$DB" 2>/dev/null || true
}
is_root() { [[ ${EUID:-$(id -u)} -eq 0 ]]; }
need_root() {
  if ! is_root && [[ $DEMO -eq 0 ]]; then
    echo -e "${RED}Esta acción necesita root. Entra como root o usa sudo panel.${R}"; pause; return 1
  fi
}
pause() { echo; read -r -p "Pulsa Enter para continuar..." _ || true; }
confirm() { local a; read -r -p "$1 [s/N]: " a; [[ "$a" =~ ^[sS]$ ]]; }
clear_screen() { if [[ $DEMO -eq 1 ]]; then printf '%s' "$BG_HOME"; else printf '%s\033[2J\033[H' "$BG_HOME"; fi; }
valid_user() { [[ "$1" =~ ^[a-z][a-z0-9_-]{2,31}$ ]]; }
today_epoch() { date +%s; }
expiry_date() { date -d "+$1 days" +%F 2>/dev/null || date -v+"$1"d +%F; }
days_left() {
  local exp="$1" now end
  now=$(today_epoch); end=$(date -d "$exp" +%s 2>/dev/null || echo "$now")
  echo $(( (end - now + 86399) / 86400 ))
}

# ---------- Base de cuentas (TSV, permisos 600) ----------
# tipo usuario vencimiento limite estado secreto creado
db_count() { [[ -f "$DB" ]] && awk -F '\t' -v t="$1" '$1==t && $5!="eliminada"{c++} END{print c+0}' "$DB" || echo 0; }
db_soon() {
  [[ -f "$DB" ]] || { echo 0; return; }
  local now; now=$(today_epoch)
  awk -F '\t' -v now="$now" '$5=="activa" { cmd="date -d \""$3"\" +%s"; cmd|getline end; close(cmd); if(end>=now && end-now<=3*86400) c++ } END{print c+0}' "$DB" 2>/dev/null || echo 0
}
db_get() { [[ -f "$DB" ]] && awk -F '\t' -v t="$1" -v u="$2" '$1==t && $2==u{print; exit}' "$DB"; }
db_upsert() {
  ensure_files; local tmp; tmp=$(mktemp)
  awk -F '\t' -v t="$1" -v u="$2" '!($1==t && $2==u)' "$DB" > "$tmp" 2>/dev/null || true
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5" "$6" "$(date +%F)" >> "$tmp"
  cat "$tmp" > "$DB"; rm -f "$tmp"; chmod 600 "$DB" 2>/dev/null || true
}
db_update_field() { # tipo usuario campo valor
  local row exp limit status secret
  row=$(db_get "$1" "$2"); [[ -n "$row" ]] || return 1
  IFS=$'\t' read -r _ _ exp limit status secret _ <<< "$row"
  case "$3" in expiry) exp="$4";; status) status="$4";; limit) limit="$4";; esac
  db_upsert "$1" "$2" "$exp" "$limit" "$status" "$secret"
}
db_delete() {
  local tmp; tmp=$(mktemp)
  awk -F '\t' -v t="$1" -v u="$2" '!($1==t && $2==u)' "$DB" > "$tmp" 2>/dev/null || true
  cat "$tmp" > "$DB"; rm -f "$tmp"; chmod 600 "$DB" 2>/dev/null || true
}

# ---------- Datos del sistema ----------
os_name() { [[ $DEMO -eq 1 ]] && { echo "Ubuntu 22.04.5 LTS"; return; }
  . /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-Linux}"; }
uptime_txt() { [[ $DEMO -eq 1 ]] && { echo "4 minutos"; return; }
  uptime -p 2>/dev/null | sed 's/^up //' || uptime; }
ip_txt() { [[ $DEMO -eq 1 ]] && { echo "•••"; return; }
  hostname -I 2>/dev/null | awk '{print $1}'; }
domain_txt() { [[ $DEMO -eq 1 ]] && { echo "tu-dominio"; return; }
  [[ -n "$DOMAIN" ]] && echo "$DOMAIN" || hostname -f 2>/dev/null || hostname; }
disk_vals() { # total uso libre porcentaje
  if [[ $DEMO -eq 1 ]]; then echo "9.8G 4.7G 4.6G 48"; return; fi
  df -h / | awk 'NR==2{gsub("%","",$5); print $2, $3, $4, $5}'
}
cpu_pct() {
  [[ $DEMO -eq 1 ]] && { echo "0.0"; return; }
  local a b idle total
  read -r _ a < /proc/stat; sleep 0.2; read -r _ b < /proc/stat
  python3 - "$a" "$b" <<'PY' 2>/dev/null || echo "0.0"
import sys
a=list(map(int,sys.argv[1].split())); b=list(map(int,sys.argv[2].split()))
idle=b[3]-a[3]; total=sum(b)-sum(a)
print(f"{(100*(1-idle/total) if total else 0):.1f}")
PY
}
ram_vals() { # usado total libre porcentaje
  if [[ $DEMO -eq 1 ]]; then echo "488M 1964M 1476M 25"; return; fi
  free -m | awk 'NR==2{printf "%dM %dM %dM %d", $3, $2, $7, ($2?100*$3/$2:0)}'
}
bar() { # porcentaje color
  local pct=${1%.*}; [[ "$pct" =~ ^[0-9]+$ ]] || pct=0; (( pct>100 )) && pct=100
  local width=10 i out=""; local filled=$(( pct*width/100 ))
  for ((i=0;i<width;i++)); do if (( i<filled )); then out+="█"; else out+="░"; fi; done
  printf '%s%s%s' "$2" "$out" "$R"
}
service_on() {
  [[ $DEMO -eq 1 ]] && return 0
  systemctl is-active --quiet "$1" 2>/dev/null
}
ssh_on() { service_on ssh || service_on sshd; }
port_on() {
  [[ $DEMO -eq 1 ]] && return 0
  ss -tln 2>/dev/null | awk '{print $4}' | grep -Eq "[:.]$1$"
}
status_pill() { # etiqueta on/off color
  if [[ "$2" == "ON" ]]; then printf '%s● %s ON' "${3:-$GREEN}" "$1";
  else printf '%s○ %s OFF' "$RED" "$1"; fi
}
online_ssh() { [[ $DEMO -eq 1 ]] && { echo 0; return; }
  who 2>/dev/null | awk '{print $1}' | sort -u | wc -l | tr -d ' '; }

header() {
  clear_screen
  echo -e "${B}${CYAN}⚡ RAYOPANEL V${VERSION}${R}  ${MUTED}Panel de control VPS${R}"
  echo -e "${ORANGE}──────────────────────────────────────────────${R}"
}
section_title() {
  header
  echo -e "${B}${CYAN}$1${R}  ${MUTED}$2${R}"
  echo -e "${ORANGE}──────────────────────────────────────────────${R}"
}
menu_row() { # num texto color [estado]
  printf ' %s[%s]%s %-30s %s\n' "$3" "$1" "$R" "$2" "${4:-}"
}
dashboard() {
  local dt du df dp cpu cores ru rt rf rp
  read -r dt du df dp <<< "$(disk_vals)"; cpu=$(cpu_pct); cores=$(nproc 2>/dev/null || echo 1); [[ $DEMO -eq 1 ]] && cores=1
  read -r ru rt rf rp <<< "$(ram_vals)"
  local xray=OFF hap=OFF sshs=OFF bhttp=OFF hcr=OFF
  service_on xray && xray=ON; service_on haproxy && hap=ON; ssh_on && sshs=ON
  port_on 80 && bhttp=ON; port_on 8880 && hcr=ON
  header
  printf ' SO: %s  Uptime: %s\n' "$(os_name)" "$(uptime_txt)"
  printf ' CPU: [%s] %s%% Cores:%s\n' "$(bar "${cpu%.*}" "$GREEN")" "$cpu" "$cores"
  printf ' RAM: [%s] %s/%s\n' "$(bar "$rp" "$VIOLET")" "$ru" "$rt"
  printf ' DISCO: [%s] %s/%s %s%%\n' "$(bar "$dp" "$AMBER")" "$du" "$dt" "$dp"
  echo -e "${ORANGE}──────────────────────────────────────────────${R}"
  printf ' %s %s %s\n' "$(status_pill XRAY "$xray")" "$(status_pill HAPROXY "$hap")" "$(status_pill SSH "$sshs")"
  printf ' %s %s\n' "$(status_pill BHTTP "$bhttp" "$CYAN")" "$(status_pill HCR "$hcr" "$CYAN")"
  printf ' Cuentas SSH:%s VM:%s VL:%s TR:%s SS:%s\n' "$(db_count ssh)" "$(db_count vmess)" "$(db_count vless)" "$(db_count trojan)" "$(db_count shadowsocks)"
  if [[ "$ONLINE_COUNTER" == "on" ]]; then
    printf ' En linea SSH:%s  Por vencer:%s\n' "$(online_ssh)" "$(db_soon)"
  else
    printf ' Contador: OFF  Por vencer:%s\n' "$(db_soon)"
  fi
  echo -e "${ORANGE}──────────────────────────────────────────────${R}"
  menu_row 01 "CONTROL USUARIOS" "$CYAN"
  menu_row 02 "OPTIMIZAR VPS" "$GREEN" "$([[ "$OPTIMIZE" == on ]] && echo '[ON]' || echo '[OFF]')"
  menu_row 03 "CONTADOR ONLINE" "$GREEN" "$([[ "$ONLINE_COUNTER" == on ]] && echo '[ON]' || echo '[OFF]')"
  menu_row 04 "AUTOINICIAR SCRIPT" "$AMBER" "$([[ "$AUTOSTART" == on ]] && echo '[ON]' || echo '[OFF]')"
  menu_row 05 "INSTALADOR PROTOCOLOS" "$VIOLET"
  menu_row 06 "UPDATE / REMOVE" "$ORANGE"
  menu_row 00 "SALIR" "$RED"
  echo -e "${ORANGE}──────────────────────────────────────────────${R}"
}
