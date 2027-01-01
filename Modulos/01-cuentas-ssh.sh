# ---------- Cuentas SSH ----------
ssh_limits_refresh() {
  [[ -d /etc/security/limits.d ]] || return 0
  local f=/etc/security/limits.d/rayopanel.conf tmp; tmp=$(mktemp)
  echo "# Generado por RayoPanel — límite de sesiones por cuenta" > "$tmp"
  awk -F '\t' '$1=="ssh" && $5=="activa" && $4+0>0{printf "%s hard maxlogins %s\n", $2, $4}' "$DB" >> "$tmp" 2>/dev/null || true
  cat "$tmp" > "$f" 2>/dev/null || true; rm -f "$tmp"
}
ssh_create() {
  need_root || return; local user pass days limit exp
  read -r -p "Usuario (minúsculas, sin espacios): " user
  valid_user "$user" || { echo -e "${RED}Usuario no válido.${R}"; pause; return; }
  id "$user" >/dev/null 2>&1 && { echo -e "${RED}Ese usuario ya existe en el VPS.${R}"; pause; return; }
  read -r -s -p "Contraseña: " pass; echo
  [[ ${#pass} -ge 6 ]] || { echo -e "${RED}Contraseña muy corta (mínimo 6).${R}"; pause; return; }
  read -r -p "Días de duración [30]: " days; days=${days:-30}
  read -r -p "Límite de conexiones [1]: " limit; limit=${limit:-1}
  [[ "$days" =~ ^[0-9]+$ && "$limit" =~ ^[0-9]+$ ]] || { echo -e "${RED}Días/límite deben ser números.${R}"; pause; return; }
  exp=$(expiry_date "$days")
  useradd -M -s /usr/sbin/nologin -e "$exp" "$user" 2>/dev/null || useradd -M -s /bin/false -e "$exp" "$user" || { echo -e "${RED}No se pudo crear el usuario.${R}"; pause; return; }
  printf '%s:%s\n' "$user" "$pass" | chpasswd || { userdel "$user" 2>/dev/null; echo -e "${RED}No se pudo poner la contraseña.${R}"; pause; return; }
  db_upsert ssh "$user" "$exp" "$limit" activa "-"; ssh_limits_refresh
  echo -e "${GREEN}Cuenta SSH creada.${R}"; echo "Usuario: $user"; echo "Vence: $exp"; echo "Límite: $limit conexión(es)"
  echo -e "${AMBER}La contraseña no se guarda en el panel; entrégala ahora.${R}"; pause
}
list_accounts() { # tipo
  local type="$1" found=0
  printf '  %-22s %-14s %-10s %s\n' "USUARIO" "VENCE" "LÍMITE" "ESTADO"
  while IFS=$'\t' read -r t u exp limit status secret created; do
    [[ "$t" == "$type" ]] || continue; found=1
    printf '  %-22s %-14s %-10s %s (%s días)\n' "$u" "$exp" "$limit" "$status" "$(days_left "$exp")"
  done < "$DB"
  [[ $found -eq 1 ]] || echo "  (sin cuentas todavía)"
}
ssh_action() { # renovar|bloquear|activar|eliminar
  need_root || return; local act="$1" user days exp
  list_accounts ssh; echo; read -r -p "Usuario: " user
  [[ -n "$(db_get ssh "$user")" ]] || { echo -e "${RED}No está en RayoPanel.${R}"; pause; return; }
  case "$act" in
    renovar) read -r -p "Días a sumar [30]: " days; days=${days:-30}
      exp=$(expiry_date "$days"); usermod -e "$exp" "$user" && db_update_field ssh "$user" expiry "$exp" && db_update_field ssh "$user" status activa
      echo -e "${GREEN}Renovada hasta $exp.${R}" ;;
    bloquear) confirm "¿Bloquear $user?" && { usermod -L "$user"; db_update_field ssh "$user" status bloqueada; echo -e "${AMBER}Bloqueada.${R}"; } ;;
    activar) usermod -U "$user" 2>/dev/null; db_update_field ssh "$user" status activa; echo -e "${GREEN}Activada.${R}" ;;
    eliminar) confirm "¿Eliminar $user del VPS?" && { userdel "$user" 2>/dev/null; db_delete ssh "$user"; echo -e "${GREEN}Eliminada.${R}"; } ;;
  esac
  ssh_limits_refresh; pause
}

