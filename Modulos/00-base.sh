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
  local width=24 i out=""; local filled=$(( pct*width/100 ))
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
  printf '%s%s╭──────────────────────────────────────────────────────────────────────────────╮%s\n' "$NAVY" "$ORANGE" "$R"
  printf '%s%s│%s%s%s              ⚡  PANEL DE CONTROL VPS  ⚡                                    %s│%s\n' "$NAVY" "$ORANGE" "$BG_HEAD" "$B" "$WHITE" "$ORANGE" "$R"
  printf '%s%s│%s%s%s                    RayoPanel · moderno y ordenado                            %s│%s\n' "$NAVY" "$ORANGE" "$BG_HEAD" "$BG_HEAD" "$CYAN" "$ORANGE" "$R"
  printf '%s%s╰──────────────────────────────────────────────────────────────────────────────╯%s\n' "$NAVY" "$ORANGE" "$R"
}
section_title() {
  header
  echo -e "${B}${CYAN}$1${R}  ${MUTED}$2${R}"
  echo -e "${ORANGE}────────────────────────────────────────────────────────────────────────────────${R}"
}
menu_row() { # num texto color [estado]
  printf '  %s[%s]%s  %s%-42s%s %s\n' "$3" "$1" "$R" "$WHITE" "$2" "$R" "${4:-}"
}
stroke_menu() { # num texto color derecha
  local right="${4:-}" label="$2" pad rlen=${#4}; [[ "$right" == "›" ]] && rlen=1
  pad=$(( 65 - ${#label} - rlen )); (( pad < 1 )) && pad=1
  printf '%s  %s%s%s╭──────────────────────────────────────────────────────────────────────────╮%s\n' "$BG_HOME" "$BG_CARD" "$B" "$3" "$R"
  printf '%s  %s%s%s│%s %s%s(%s)%s%s ➜ %s%*s%s%s %s%s│%s\n' "$BG_HOME" "$BG_CARD" "$B" "$3" "$BG_CARD" "$BG_CHIP" "$3" "$1" "$BG_CARD" "$WHITE" "$label" "$pad" "" "$BG_CARD" "$right" "$B" "$3" "$R"
  printf '%s  %s%s%s╰──────────────────────────────────────────────────────────────────────────╯%s\n' "$BG_HOME" "$BG_CARD" "$B" "$3" "$R"
}
pill_top() { # texto color fondo -> ╭───╮ del ancho del texto+2
  local t=" $1 " n=${#1}; n=$((n+2))
  printf '%s%s%s╭' "$3" "$B" "$2"; printf '─%.0s' $(seq 1 $n); printf '╮%s' "$R"
}
pill_mid() { printf '%s%s%s│%s %s %s│%s' "$3" "$B" "$2" "$3" "$1" "$2" "$R"; }
pill_bot() {
  local n=${#1}; n=$((n+2))
  printf '%s%s%s╰' "$3" "$B" "$2"; printf '─%.0s' $(seq 1 $n); printf '╯%s' "$R"
}

dashboard() {
  local dt du df dp cpu cores ru rt rf rp
  read -r dt du df dp <<< "$(disk_vals)"; cpu=$(cpu_pct); cores=$(nproc 2>/dev/null || echo 1); [[ $DEMO -eq 1 ]] && cores=1
  read -r ru rt rf rp <<< "$(ram_vals)"
  local xray=OFF hap=OFF sshs=OFF bhttp=OFF hcr=OFF
  service_on xray && xray=ON; service_on haproxy && hap=ON; ssh_on && sshs=ON
  port_on 80 && bhttp=ON; port_on 8880 && hcr=ON
  header
  printf '  %sOS%s       : %s\n' "$CYAN" "$R" "$(os_name)"
  printf '  %sUPTIME%s   : %s\n' "$CYAN" "$R" "$(uptime_txt)"
  printf '  %sIP / DOM%s : %s  /  %s\n' "$CYAN" "$R" "$(ip_txt)" "$(domain_txt)"
  printf '  %sCPU%s      : %s  %s%% · Cores: %s\n' "$CYAN" "$R" "$(bar "${cpu%.*}" "$GREEN")" "$cpu" "$cores"
  printf '  %sRAM%s      : %s  %s/%s libre %s\n' "$CYAN" "$R" "$(bar "$rp" "$VIOLET")" "$ru" "$rt" "$rf"
  printf '  %sDISCO%s    : %s  %s/%s · %s%%\n' "$CYAN" "$R" "$(bar "$dp" "$AMBER")" "$du" "$dt" "$dp"
  echo -e "${ORANGE}────────────────────────────────────────────────────────────────────────────────${R}"
  printf '  %sSERVICIOS%s   %s%s( %s )%s  %s%s( %s )%s  %s%s( %s )%s\n' "$B$WHITE" "$R" "$BG_PILL_G" "$GREEN" "$(status_pill XRAY "$xray")" "$R" "$BG_PILL_G" "$GREEN" "$(status_pill HAPROXY "$hap")" "$R" "$BG_PILL_G" "$GREEN" "$(status_pill SSH "$sshs")" "$R"
  printf '  %sTÚNELES%s     %s%s( %s )%s  %s%s( %s )%s\n' "$B$WHITE" "$R" "$BG_PILL_C" "$CYAN" "$(status_pill BHTTP "$bhttp" "$CYAN")" "$R" "$BG_PILL_C" "$CYAN" "$(status_pill HCR "$hcr" "$CYAN")" "$R"
  printf '%s  %s%s%s╭──────────────────────────────────────────────────────────────────────────╮%s\n' "$BG_HOME" "$BG_CARD" "$B" "$ORANGE" "$R"
  printf '%s  %s%s│%s %sCUENTAS%s   %sSSH: %s   VM: %s   VL: %s   TR: %s   SS: %s%s                         %s│%s\n' "$BG_HOME" "$BG_CARD" "$B$ORANGE" "$BG_CARD" "$ORANGE" "$BG_CARD" "$CYAN" "$(db_count ssh)" "$(db_count vmess)" "$(db_count vless)" "$(db_count trojan)" "$(db_count shadowsocks)" "$BG_CARD" "$B$ORANGE" "$R"
  if [[ "$ONLINE_COUNTER" == "on" ]]; then
    printf '%s  %s%s│%s %sEN LÍNEA%s  %sSSH: %s   VMESS: —   VLESS: —%s   %s%s( Por vencer: %s )%s               %s│%s\n' "$BG_HOME" "$BG_CARD" "$B$ORANGE" "$BG_CARD" "$ORANGE" "$BG_CARD" "$GREEN" "$(online_ssh)" "$BG_CARD" "$BG_PILL_A" "$AMBER" "$(db_soon)" "$BG_CARD" "$B$ORANGE" "$R"
  else
    printf '%s  %s%s│%s %sEN LÍNEA%s  %scontador apagado%s   %s%s( Por vencer: %s )%s                           %s│%s\n' "$BG_HOME" "$BG_CARD" "$B$ORANGE" "$BG_CARD" "$ORANGE" "$BG_CARD" "$MUTED" "$BG_CARD" "$BG_PILL_A" "$AMBER" "$(db_soon)" "$BG_CARD" "$B$ORANGE" "$R"
  fi
  printf '%s  %s%s%s╰──────────────────────────────────────────────────────────────────────────╯%s\n' "$BG_HOME" "$BG_CARD" "$B" "$ORANGE" "$R"
  stroke_menu 01 "CONTROL USUARIOS  (SSH / SSL / VMESS)" "$CYAN" "›"
  stroke_menu 02 "OPTIMIZAR VPS" "$GREEN" "$([[ "$OPTIMIZE" == on ]] && echo '[ON]' || echo '[OFF]')"
  stroke_menu 03 "CONTADOR ONLINE USERS" "$GREEN" "$([[ "$ONLINE_COUNTER" == on ]] && echo '[ON]' || echo '[OFF]')"
  stroke_menu 04 "AUTOINICIAR SCRIPT" "$AMBER" "$([[ "$AUTOSTART" == on ]] && echo '[ON]' || echo '[OFF]')"
  stroke_menu 05 "INSTALADOR DE PROTOCOLOS" "$VIOLET" "›"
  printf '%s  %s%s%s╭────────────────────────────────────╮%s%s  %s%s%s╭───────────────────────────────────╮%s\n' "$BG_HOME" "$BG_CARD" "$B" "$ORANGE" "$BG_HOME" "$BG_HOME" "$BG_CARD" "$B" "$RED" "$R"
  printf '%s  %s%s│%s %s%s(06)%s%s ➜ [!] UPDATE / REMOVE         %s│%s  %s%s│%s %s%s(0 )%s%s = [ SALIR ]                   %s│%s\n' "$BG_HOME" "$BG_CARD" "$B$ORANGE" "$BG_CARD" "$BG_CHIP" "$ORANGE" "$BG_CARD" "$WHITE" "$B$ORANGE" "$BG_HOME" "$BG_CARD" "$B$RED" "$BG_CARD" "$BG_CHIP" "$RED" "$BG_CARD" "$WHITE" "$B$RED" "$R"
  printf '%s  %s%s%s╰────────────────────────────────────╯%s%s  %s%s%s╰───────────────────────────────────╯%s\n' "$BG_HOME" "$BG_CARD" "$B" "$ORANGE" "$BG_HOME" "$BG_HOME" "$BG_CARD" "$B" "$RED" "$R"
  printf '%s        %s%s%s                    RAYOPANEL  V%s  ·  LISTO                    %s\n' "$BG_HOME" "$BG_GREEN" "$B" "$WHITE" "$VERSION" "$R"
  echo
}

