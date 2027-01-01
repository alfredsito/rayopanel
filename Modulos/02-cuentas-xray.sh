# ---------- Cuentas Xray (VMess/VLESS/Trojan) ----------
xray_config() {
  local c
  for c in "${RAYOPANEL_XRAY_CONFIG:-}" /usr/local/etc/xray/config.json /etc/xray/config.json /etc/v2ray/config.json /usr/local/etc/v2ray/config.json; do
    [[ -n "$c" && -f "$c" ]] && { echo "$c"; return; }
  done
}
xray_backup() {
  local cfg="$1"; mkdir -p "$BACKUP_DIR"
  cp -a "$cfg" "$BACKUP_DIR/xray-$(date +%Y%m%d-%H%M%S).json" && ls -t "$BACKUP_DIR"/xray-*.json | head -1
}
xray_validate_restart() { # config respaldo
  local cfg="$1" bak="$2" bin=""
  command -v xray >/dev/null && bin=xray
  [[ -x /usr/local/bin/xray ]] && bin=/usr/local/bin/xray
  if [[ -n "$bin" ]] && ! "$bin" run -test -config "$cfg" >/dev/null 2>&1; then
    cp -a "$bak" "$cfg"; echo -e "${RED}La configuración nueva no validó; restauré el respaldo.${R}"; return 1
  fi
  if systemctl is-enabled xray >/dev/null 2>&1 || systemctl is-active xray >/dev/null 2>&1; then
    if ! systemctl restart xray; then cp -a "$bak" "$cfg"; systemctl restart xray 2>/dev/null || true
      echo -e "${RED}Xray no reinició; restauré el respaldo.${R}"; return 1; fi
  fi
}
xray_edit() { # add|remove protocolo usuario secreto
  local action="$1" proto="$2" user="$3" secret="$4" cfg bak
  cfg=$(xray_config)
  [[ -n "$cfg" ]] || { echo -e "${RED}No encontré la configuración de Xray en las rutas conocidas.${R}"; echo "Rutas revisadas: /usr/local/etc/xray, /etc/xray, /etc/v2ray."; return 1; }
  command -v python3 >/dev/null || { echo -e "${RED}Falta python3 para editar Xray con seguridad.${R}"; return 1; }
  bak=$(xray_backup "$cfg") || return 1
  if ! python3 - "$cfg" "$action" "$proto" "$user" "$secret" <<'PY'
import json, sys
path, action, proto, user, secret = sys.argv[1:6]
with open(path, encoding="utf-8") as f: data=json.load(f)
inbounds=data.get("inbounds") or []
target=None
for ib in inbounds:
    if str(ib.get("protocol","")).lower()==proto:
        target=ib; break
if target is None: sys.exit(3)
settings=target.setdefault("settings",{}); clients=settings.setdefault("clients",[])
email=f"{user}@rayopanel"
clients[:]=[c for c in clients if c.get("email")!=email]
if action=="add":
    if proto in ("vmess","vless"): clients.append({"id":secret,"email":email})
    elif proto=="trojan": clients.append({"password":secret,"email":email})
    else: sys.exit(4)
with open(path,"w",encoding="utf-8") as f: json.dump(data,f,indent=2,ensure_ascii=False); f.write("\n")
PY
  then
    cp -a "$bak" "$cfg"
    echo -e "${RED}No pude editar Xray (¿inbound $proto existe? ¿JSON con comentarios?). Respaldo restaurado.${R}"; return 1
  fi
  xray_validate_restart "$cfg" "$bak"
}
new_uuid() { cat /proc/sys/kernel/random/uuid 2>/dev/null || python3 -c 'import uuid;print(uuid.uuid4())'; }
xray_create() { # tipo
  need_root || return; local type="$1" user days limit exp secret
  read -r -p "Usuario: " user; valid_user "$user" || { echo -e "${RED}Usuario no válido.${R}"; pause; return; }
  [[ -z "$(db_get "$type" "$user")" ]] || { echo -e "${RED}Ya existe esa cuenta $type.${R}"; pause; return; }
  read -r -p "Días de duración [30]: " days; days=${days:-30}
  read -r -p "Límite de conexiones [1]: " limit; limit=${limit:-1}
  [[ "$days" =~ ^[0-9]+$ && "$limit" =~ ^[0-9]+$ ]] || { echo -e "${RED}Días/límite deben ser números.${R}"; pause; return; }
  exp=$(expiry_date "$days")
  if [[ "$type" == "trojan" ]]; then read -r -s -p "Contraseña Trojan: " secret; echo; [[ ${#secret} -ge 6 ]] || { echo -e "${RED}Muy corta.${R}"; pause; return; }
  else secret=$(new_uuid); fi
  if xray_edit add "$type" "$user" "$secret"; then
    db_upsert "$type" "$user" "$exp" "$limit" activa "$secret"
    echo -e "${GREEN}Cuenta $type creada.${R}"; echo "Usuario: $user"; echo "Vence: $exp"
    if [[ "$type" == "trojan" ]]; then echo "Contraseña: (la que escribiste)"; else echo "UUID: $secret"; fi
    [[ -n "$DOMAIN" ]] && echo "Dominio: $DOMAIN" || echo -e "${AMBER}Configura tu dominio en Menú Extras para armar enlaces.${R}"
  fi
  pause
}
xray_action() { # tipo renovar|bloquear|activar|eliminar
  need_root || return; local type="$1" act="$2" user days exp row secret
  list_accounts "$type"; echo; read -r -p "Usuario: " user
  row=$(db_get "$type" "$user"); [[ -n "$row" ]] || { echo -e "${RED}No está en RayoPanel.${R}"; pause; return; }
  IFS=$'\t' read -r _ _ _ _ _ secret _ <<< "$row"
  case "$act" in
    renovar) read -r -p "Días a sumar [30]: " days; days=${days:-30}; exp=$(expiry_date "$days")
      db_update_field "$type" "$user" expiry "$exp"; db_update_field "$type" "$user" status activa
      xray_edit add "$type" "$user" "$secret" && echo -e "${GREEN}Renovada hasta $exp.${R}" ;;
    bloquear) confirm "¿Bloquear $user?" && xray_edit remove "$type" "$user" "$secret" && { db_update_field "$type" "$user" status bloqueada; echo -e "${AMBER}Bloqueada.${R}"; } ;;
    activar) xray_edit add "$type" "$user" "$secret" && { db_update_field "$type" "$user" status activa; echo -e "${GREEN}Activada.${R}"; } ;;
    eliminar) confirm "¿Eliminar $user?" && xray_edit remove "$type" "$user" "$secret" && { db_delete "$type" "$user"; echo -e "${GREEN}Eliminada.${R}"; } ;;
  esac
  pause
}
account_menu() { # tipo titulo
  local type="$1" title="$2" op
  while true; do
    section_title "$title" "crear · renovar · bloquear · eliminar"
    list_accounts "$type"; echo
    menu_row 01 "Crear cuenta" "$GREEN"
    menu_row 02 "Renovar cuenta" "$CYAN"
    menu_row 03 "Bloquear cuenta" "$AMBER"
    menu_row 04 "Activar cuenta" "$GREEN"
    menu_row 05 "Eliminar cuenta" "$RED"
    menu_row 00 "Volver" "$MUTED"
    echo; read -r -p "Seleccione una opción: " op
    case "$op" in
      1|01) if [[ "$type" == "ssh" ]]; then ssh_create; else xray_create "$type"; fi ;;
      2|02) if [[ "$type" == "ssh" ]]; then ssh_action renovar; else xray_action "$type" renovar; fi ;;
      3|03) if [[ "$type" == "ssh" ]]; then ssh_action bloquear; else xray_action "$type" bloquear; fi ;;
      4|04) if [[ "$type" == "ssh" ]]; then ssh_action activar; else xray_action "$type" activar; fi ;;
      5|05) if [[ "$type" == "ssh" ]]; then ssh_action eliminar; else xray_action "$type" eliminar; fi ;;
      0|00) return ;;
      *) echo -e "${RED}Opción no válida.${R}"; pause ;;
    esac
  done
}
ssh_ovpn_menu() {
  local op
  while true; do
    section_title "SSH & OVPN" "cuentas SSH y estado OpenVPN"
    printf '  SSH: %s    OpenVPN: %s\n\n' "$(ssh_on && echo ON || echo OFF)" "$(service_on openvpn && echo ON || service_on openvpn-server@server && echo ON || echo OFF)"
    menu_row 01 "Cuentas SSH" "$CYAN"
    menu_row 02 "Estado OpenVPN" "$VIOLET"
    menu_row 00 "Volver" "$MUTED"
    echo; read -r -p "Seleccione una opción: " op
    case "$op" in
      1|01) account_menu ssh "CUENTAS SSH" ;;
      2|02) systemctl status openvpn --no-pager 2>/dev/null || systemctl status 'openvpn-server@*' --no-pager 2>/dev/null || echo "OpenVPN no está instalado o no tiene servicio systemd."; pause ;;
      0|00) return ;;
      *) echo -e "${RED}Opción no válida.${R}"; pause ;;
    esac
  done
}

