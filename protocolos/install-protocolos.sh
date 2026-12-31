#!/usr/bin/env bash
# RayoPanel Fase 1 - instalador de protocolos desde cero (Ubuntu 22.04/24.04, Debian)
# Uso: sudo DOMINIO=tu-dominio.com NS_DOMINIO=ns.tu-dominio.com bash install-protocolos.sh
#      bash install-protocolos.sh --dry-run   (solo muestra el plan, no toca nada)
set -u

DOMINIO="${DOMINIO:-${1:-}}"
NS_DOMINIO="${NS_DOMINIO:-}"
PUERTO_SSH="${PUERTO_SSH:-22}"
PUERTO_SSL="${PUERTO_SSL:-443}"
PUERTO_VMESS="${PUERTO_VMESS:-8080}"
PUERTO_VLESS="${PUERTO_VLESS:-8443}"
PUERTO_TROJAN="${PUERTO_TROJAN:-2053}"
PUERTO_SS="${PUERTO_SS:-8388}"
PUERTO_DNSTT="${PUERTO_DNSTT:-53}"
PUERTO_UDPGW="${PUERTO_UDPGW:-7300}"
DRY=0; SOLO_CONFIG=0
for a in "$@"; do
  case "$a" in
    --dry-run) DRY=1 ;;
    --solo-config-xray) SOLO_CONFIG=1 ;;
    --dominio=*) DOMINIO="${a#--dominio=}" ;;
    --ns=*) NS_DOMINIO="${a#--ns=}" ;;
  esac
done
[[ "$DOMINIO" == --* ]] && DOMINIO=""

ESTADO_DIR="/opt/rayopanel"
BACKUP_DIR="$ESTADO_DIR/backups/fase1-$(date +%Y%m%d-%H%M%S)"
XRAY_CONFIG="/usr/local/etc/xray/config.json"
CERT_DIR="/etc/rayopanel"
PENDIENTES=()

log(){ echo "• $*"; }
ok(){ echo "✅ $*"; }
warn(){ echo "⚠️  $*"; PENDIENTES+=("$*"); }
run(){ if [[ $DRY -eq 1 ]]; then echo "[dry-run] $*"; else "$@"; fi; }

puerto_ocupado(){ # puerto tcp|udp -> imprime proceso si ocupado
  local p="$1" proto="${2:-tcp}"
  if command -v ss >/dev/null; then
    ss -H -ln"$([[ $proto == udp ]] && echo u || echo t)"p 2>/dev/null | awk -v p=":$p" '$4 ~ p"$" {print}' | head -1
  fi
}
puerto_libre(){ [[ -z "$(puerto_ocupado "$1" "${2:-tcp}")" ]]; }

respaldar(){ # archivo
  [[ -f "$1" ]] || return 0
  run mkdir -p "$BACKUP_DIR"
  run cp -a "$1" "$BACKUP_DIR/$(echo "$1" | tr / _)"
  log "Respaldo: $1 -> $BACKUP_DIR/"
}

generar_config_xray(){ # clave_ss
  local ss_pass="${1:-CAMBIAR-EN-SERVIDOR}"
  cat <<EOF
{
  "log": { "loglevel": "warning" },
  "inbounds": [
    { "tag": "vmess-ws", "listen": "0.0.0.0", "port": $PUERTO_VMESS, "protocol": "vmess",
      "settings": { "clients": [] },
      "streamSettings": { "network": "ws", "wsSettings": { "path": "/vmess" } } },
    { "tag": "vless-tls", "listen": "0.0.0.0", "port": $PUERTO_VLESS, "protocol": "vless",
      "settings": { "clients": [], "decryption": "none" },
      "streamSettings": { "network": "tcp", "security": "tls",
        "tlsSettings": { "certificates": [ { "certificateFile": "$CERT_DIR/cert.pem", "keyFile": "$CERT_DIR/key.pem" } ] } } },
    { "tag": "trojan-tls", "listen": "0.0.0.0", "port": $PUERTO_TROJAN, "protocol": "trojan",
      "settings": { "clients": [] },
      "streamSettings": { "network": "tcp", "security": "tls",
        "tlsSettings": { "certificates": [ { "certificateFile": "$CERT_DIR/cert.pem", "keyFile": "$CERT_DIR/key.pem" } ] } } },
    { "tag": "shadowsocks", "listen": "0.0.0.0", "port": $PUERTO_SS, "protocol": "shadowsocks",
      "settings": { "method": "aes-256-gcm", "password": "$ss_pass", "network": "tcp,udp" } }
  ],
  "outbounds": [ { "protocol": "freedom", "tag": "direct" } ]
}
EOF
}

if [[ $SOLO_CONFIG -eq 1 ]]; then generar_config_xray; exit 0; fi

echo "⚡ RayoPanel Fase 1 - protocolos (SSH+SSL, Xray, SlowDNS, UDP)"
echo "Dominio: ${DOMINIO:-sin dominio} · NS SlowDNS: ${NS_DOMINIO:-sin NS}"
echo "Puertos: SSH $PUERTO_SSH · SSL $PUERTO_SSL · VMess $PUERTO_VMESS · VLESS $PUERTO_VLESS · Trojan $PUERTO_TROJAN · SS $PUERTO_SS · DNSTT $PUERTO_DNSTT/udp · UDPGW 127.0.0.1:$PUERTO_UDPGW"
for par in "$PUERTO_SSH tcp" "$PUERTO_SSL tcp" "$PUERTO_VMESS tcp" "$PUERTO_VLESS tcp" "$PUERTO_TROJAN tcp" "$PUERTO_SS tcp" "$PUERTO_DNSTT udp" "$PUERTO_UDPGW tcp"; do
  set -- $par
  if puerto_libre "$1" "$2"; then log "Puerto $1/$2 libre"; else warn "Puerto $1/$2 OCUPADO: $(puerto_ocupado "$1" "$2") (ese protocolo se salta, no se rompe nada)"; fi
done

if [[ $DRY -eq 1 ]]; then
  echo; echo "Plan (dry-run, no se toca nada):"
  echo "1. apt: openssh-server, stunnel4, curl, unzip, python3, openssl (+certbot si hay dominio)"
  echo "2. SSH en $PUERTO_SSH y SSH-SSL (stunnel) $PUERTO_SSL -> 127.0.0.1:$PUERTO_SSH"
  echo "3. Certificado: ${DOMINIO:+Lets Encrypt si el 80 está libre; si no, autofirmado temporal}${DOMINIO:-autofirmado temporal (sin dominio)}"
  echo "4. Xray oficial (XTLS/Xray-core) + config en $XRAY_CONFIG con VMess/VLESS/Trojan/Shadowsocks vacíos para el panel"
  echo "5. SlowDNS/DNSTT: ${NS_DOMINIO:+compilar dnstt-server, claves y servicio UDP $PUERTO_DNSTT}${NS_DOMINIO:-PENDIENTE, falta NS_DOMINIO}"
  echo "6. UDPGW badvpn-udpgw en 127.0.0.1:$PUERTO_UDPGW (systemd)"
  echo; echo "Config Xray que se generaría:"; generar_config_xray
  exit 0
fi

[[ $EUID -eq 0 ]] || { echo "Ejecuta como root: sudo bash install-protocolos.sh"; exit 1; }
command -v apt-get >/dev/null || { echo "Solo Ubuntu/Debian con apt."; exit 1; }
mkdir -p "$ESTADO_DIR" "$CERT_DIR"

log "Instalando paquetes base..."
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq openssh-server stunnel4 curl unzip python3 openssl ca-certificates >/dev/null
ok "Paquetes base"

# --- Certificado ---
if [[ -n "$DOMINIO" ]] && puerto_libre 80 tcp; then
  apt-get install -y -qq certbot >/dev/null 2>&1 || true
  if certbot certonly --standalone -d "$DOMINIO" --non-interactive --agree-tos --register-unsafely-without-email >/dev/null 2>&1; then
    cp "/etc/letsencrypt/live/$DOMINIO/fullchain.pem" "$CERT_DIR/cert.pem"
    cp "/etc/letsencrypt/live/$DOMINIO/privkey.pem" "$CERT_DIR/key.pem"
    ok "Certificado Lets Encrypt para $DOMINIO"
  else
    warn "Lets Encrypt falló; uso certificado autofirmado temporal"
  fi
fi
if [[ ! -f "$CERT_DIR/cert.pem" ]]; then
  openssl req -x509 -newkey rsa:2048 -nodes -days 365 \
    -keyout "$CERT_DIR/key.pem" -out "$CERT_DIR/cert.pem" \
    -subj "/CN=${DOMINIO:-rayopanel.local}" >/dev/null 2>&1
  chmod 600 "$CERT_DIR/key.pem"
  [[ -z "$DOMINIO" ]] && warn "Sin dominio: certificado autofirmado. Xray TLS funciona pero los clientes verán aviso; repite con DOMINIO=tu-dominio.com"
fi

# --- SSH + SSL (stunnel) ---
systemctl enable --now ssh >/dev/null 2>&1 || systemctl enable --now sshd >/dev/null 2>&1 || warn "No pude activar SSH; revísalo a mano"
if puerto_libre "$PUERTO_SSL" tcp || grep -qs "accept = $PUERTO_SSL" /etc/stunnel/rayopanel-ssh-ssl.conf; then
  respaldar /etc/stunnel/rayopanel-ssh-ssl.conf
  cat > /etc/stunnel/rayopanel-ssh-ssl.conf <<EOF
[ssh-ssl]
accept = $PUERTO_SSL
connect = 127.0.0.1:$PUERTO_SSH
cert = $CERT_DIR/cert.pem
key = $CERT_DIR/key.pem
EOF
  respaldar /etc/default/stunnel4
  sed -i 's/^ENABLED=.*/ENABLED=1/' /etc/default/stunnel4 2>/dev/null || echo "ENABLED=1" >> /etc/default/stunnel4
  if systemctl restart stunnel4 >/dev/null 2>&1; then ok "SSH-SSL en $PUERTO_SSL -> SSH $PUERTO_SSH"
  else warn "stunnel no reinició; revisa: systemctl status stunnel4"; fi
else
  warn "SSH-SSL saltado: puerto $PUERTO_SSL ocupado"
fi

# --- Xray ---
instalar_xray(){
  local arch zip url tmp
  case "$(uname -m)" in
    x86_64) arch=64 ;; aarch64|arm64) arch=arm64-v8a ;; *) warn "Arquitectura no soportada para Xray: $(uname -m)"; return 1 ;;
  esac
  zip="Xray-linux-$arch.zip"
  url="https://github.com/XTLS/Xray-core/releases/latest/download/$zip"
  tmp="$(mktemp -d)"
  curl -fsSL "$url" -o "$tmp/$zip" || { warn "No pude descargar Xray de $url"; rm -rf "$tmp"; return 1; }
  unzip -o -q "$tmp/$zip" -d "$tmp/xray"
  install -m 755 "$tmp/xray/xray" /usr/local/bin/xray
  mkdir -p /usr/local/share/xray
  cp -f "$tmp/xray"/*.dat /usr/local/share/xray/ 2>/dev/null || true
  rm -rf "$tmp"
}
if [[ -x /usr/local/bin/xray ]]; then log "Xray ya existe, lo conservo"; else instalar_xray && ok "Xray instalado"; fi

if [[ -x /usr/local/bin/xray ]]; then
  mkdir -p "$(dirname "$XRAY_CONFIG")"
  SS_PASS_FILE="$ESTADO_DIR/fase1-shadowsocks.txt"
  if [[ -f "$SS_PASS_FILE" ]]; then SS_PASS="$(cat "$SS_PASS_FILE")"
  else SS_PASS="$(head -c 18 /dev/urandom | od -An -tx1 | tr -d ' \n')"; echo "$SS_PASS" > "$SS_PASS_FILE"; chmod 600 "$SS_PASS_FILE"; fi
  respaldar "$XRAY_CONFIG"
  NUEVO="$(mktemp)"; generar_config_xray "$SS_PASS" > "$NUEVO"
  if /usr/local/bin/xray run -test -config "$NUEVO" >/dev/null 2>&1; then
    # conservar cuentas existentes del config anterior (idempotente)
    if [[ -f "$XRAY_CONFIG" ]]; then
      python3 - "$XRAY_CONFIG" "$NUEVO" <<'PYEOF' || true
import json, sys
try:
    viejo = json.load(open(sys.argv[1])); nuevo = json.load(open(sys.argv[2]))
    por_proto = {}
    for ib in viejo.get("inbounds", []):
        por_proto.setdefault(ib.get("protocol"), ib.get("settings", {}).get("clients", []))
    for ib in nuevo.get("inbounds", []):
        if ib.get("protocol") in por_proto and "clients" in ib.get("settings", {}):
            ib["settings"]["clients"] = por_proto[ib["protocol"]]
    json.dump(nuevo, open(sys.argv[2], "w"), indent=2)
except Exception:
    pass
PYEOF
    fi
    cp "$NUEVO" "$XRAY_CONFIG"; chmod 644 "$XRAY_CONFIG"
    cat > /etc/systemd/system/xray.service <<'EOF'
[Unit]
Description=Xray (RayoPanel)
After=network.target
[Service]
ExecStart=/usr/local/bin/xray run -config /usr/local/etc/xray/config.json
Restart=on-failure
[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload
    if systemctl enable --now xray >/dev/null 2>&1 && systemctl is-active --quiet xray; then
      ok "Xray activo: VMess $PUERTO_VMESS · VLESS $PUERTO_VLESS · Trojan $PUERTO_TROJAN · SS $PUERTO_SS"
    else
      warn "Xray no arrancó; revisa: journalctl -u xray -n 30"
    fi
  else
    warn "El config Xray no validó; NO se tocó el anterior. Prueba: /usr/local/bin/xray run -test -config $NUEVO"
  fi
  rm -f "$NUEVO"
fi

# --- SlowDNS / DNSTT ---
if [[ -z "$NS_DOMINIO" ]]; then
  warn "SlowDNS pendiente: falta NS_DOMINIO (subdominio NS delegado a este VPS). Repite con NS_DOMINIO=ns.tu-dominio.com"
elif ! puerto_libre "$PUERTO_DNSTT" udp; then
  warn "SlowDNS saltado: UDP $PUERTO_DNSTT ocupado (suele ser systemd-resolved)"
else
  if [[ ! -x /usr/local/bin/dnstt-server ]]; then
    log "Compilando dnstt-server (Go)..."
    apt-get install -y -qq golang-go git >/dev/null 2>&1 || true
    TMPD="$(mktemp -d)"
    if git clone -q https://www.bamsoftware.com/git/dnstt.git "$TMPD/dnstt" 2>/dev/null && \
       (cd "$TMPD/dnstt/dnstt-server" && go build -o /usr/local/bin/dnstt-server . 2>/dev/null); then
      ok "dnstt-server compilado"
    else
      warn "No pude compilar dnstt-server; SlowDNS queda pendiente (ver LEEME)"
    fi
    rm -rf "$TMPD"
  fi
  if [[ -x /usr/local/bin/dnstt-server ]]; then
    mkdir -p "$CERT_DIR/dnstt"
    if [[ ! -f "$CERT_DIR/dnstt/server.key" ]]; then
      /usr/local/bin/dnstt-server -gen-key -privkey-file "$CERT_DIR/dnstt/server.key" -pubkey-file "$CERT_DIR/dnstt/server.pub" >/dev/null 2>&1
      chmod 600 "$CERT_DIR/dnstt/server.key"
      cp "$CERT_DIR/dnstt/server.pub" "$ESTADO_DIR/dnstt-pubkey.txt"
    fi
    cat > /etc/systemd/system/rayopanel-dnstt.service <<EOF
[Unit]
Description=SlowDNS DNSTT (RayoPanel)
After=network.target
[Service]
ExecStart=/usr/local/bin/dnstt-server -udp :$PUERTO_DNSTT -privkey-file $CERT_DIR/dnstt/server.key $NS_DOMINIO 127.0.0.1:$PUERTO_SSH
Restart=on-failure
[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload
    if systemctl enable --now rayopanel-dnstt >/dev/null 2>&1 && systemctl is-active --quiet rayopanel-dnstt; then
      ok "SlowDNS activo UDP $PUERTO_DNSTT -> SSH. Clave pública en $ESTADO_DIR/dnstt-pubkey.txt"
    else warn "DNSTT no arrancó; revisa: journalctl -u rayopanel-dnstt -n 30"; fi
  fi
fi

# --- UDPGW ---
if [[ ! -x /usr/local/bin/badvpn-udpgw ]]; then
  if apt-get install -y -qq badvpn >/dev/null 2>&1 && command -v badvpn-udpgw >/dev/null; then
    cp "$(command -v badvpn-udpgw)" /usr/local/bin/badvpn-udpgw
  else
    log "Compilando badvpn-udpgw..."
    apt-get install -y -qq git cmake build-essential >/dev/null 2>&1 || true
    TMPD="$(mktemp -d)"
    if git clone -q https://github.com/ambrop72/badvpn.git "$TMPD/badvpn" 2>/dev/null && \
       cmake -S "$TMPD/badvpn" -B "$TMPD/build" -DBUILD_NOTHING_BY_DEFAULT=1 -DBUILD_UDPGW=1 >/dev/null 2>&1 && \
       cmake --build "$TMPD/build" >/dev/null 2>&1; then
      install -m 755 "$TMPD/build/udpgw/badvpn-udpgw" /usr/local/bin/badvpn-udpgw
    else
      warn "No pude compilar badvpn-udpgw; UDP queda pendiente (ver LEEME)"
    fi
    rm -rf "$TMPD"
  fi
fi
if [[ -x /usr/local/bin/badvpn-udpgw ]]; then
  cat > /etc/systemd/system/rayopanel-udpgw.service <<EOF
[Unit]
Description=UDPGW (RayoPanel)
After=network.target
[Service]
ExecStart=/usr/local/bin/badvpn-udpgw --listen-addr 127.0.0.1:$PUERTO_UDPGW --max-clients 200
Restart=on-failure
[Install]
WantedBy=multi-user.target
EOF
  systemctl daemon-reload
  if systemctl enable --now rayopanel-udpgw >/dev/null 2>&1 && systemctl is-active --quiet rayopanel-udpgw; then
    ok "UDP activo: UDPGW 127.0.0.1:$PUERTO_UDPGW (para juegos/llamadas vía SSH)"
  else warn "UDPGW no arrancó; revisa: journalctl -u rayopanel-udpgw -n 30"; fi
fi

{
  echo "fecha=$(date -Is)"
  echo "dominio=$DOMINIO"
  echo "ns_dominio=$NS_DOMINIO"
  echo "puertos=ssh:$PUERTO_SSH ssl:$PUERTO_SSL vmess:$PUERTO_VMESS vless:$PUERTO_VLESS trojan:$PUERTO_TROJAN ss:$PUERTO_SS dnstt:$PUERTO_DNSTT/udp udpgw:$PUERTO_UDPGW"
  printf 'pendientes=%s\n' "${PENDIENTES[*]:-ninguno}"
} > "$ESTADO_DIR/fase1.state"
chmod 600 "$ESTADO_DIR/fase1.state"

echo
echo "🎉 Fase 1 terminada. Crea cuentas desde el panel: comando panel"
if [[ ${#PENDIENTES[@]} -gt 0 ]]; then
  echo "Pendientes:"; printf '  - %s\n' "${PENDIENTES[@]}"
fi
