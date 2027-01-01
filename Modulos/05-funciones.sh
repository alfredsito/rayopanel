# ---------- Funciones estilo ejemplo, codigo propio RayoPanel ----------
ssh_teste() {
  need_root || return; local user="teste$((RANDOM%9000+1000))" pass hours exp
  pass=$(tr -dc 'a-z0-9' </dev/urandom | head -c 8)
  read -r -p "Horas de prueba [2]: " hours; hours=${hours:-2}
  [[ "$hours" =~ ^[0-9]+$ ]] || { echo "Horas no validas."; pause; return; }
  exp=$(date -d "+$hours hours" +%F)
  useradd -M -s /usr/sbin/nologin -e "$exp" "$user" 2>/dev/null || { echo "No se pudo crear."; pause; return; }
  printf '%s:%s\n' "$user" "$pass" | chpasswd
  db_upsert ssh "$user" "$exp" 1 activa "-"; ssh_limits_refresh
  echo "Cuenta de prueba creada ($hours h aprox, vence $exp)"
  echo "Usuario: $user"; echo "Contrasena: $pass"; pause
}
ssh_cambiar_pass() {
  need_root || return; local user pass
  list_accounts ssh; read -r -p "Usuario: " user
  [[ -n "$(db_get ssh "$user")" ]] || { echo "No esta en RayoPanel."; pause; return; }
  read -r -s -p "Nueva contrasena: " pass; echo
  [[ ${#pass} -ge 6 ]] || { echo "Muy corta (minimo 6)."; pause; return; }
  printf '%s:%s\n' "$user" "$pass" | chpasswd && echo "Contrasena cambiada."
  pause
}
ssh_cambiar_limite() {
  need_root || return; local user limit
  list_accounts ssh; read -r -p "Usuario: " user
  [[ -n "$(db_get ssh "$user")" ]] || { echo "No esta en RayoPanel."; pause; return; }
  read -r -p "Nuevo limite de conexiones: " limit
  [[ "$limit" =~ ^[0-9]+$ ]] || { echo "Debe ser numero."; pause; return; }
  db_update_field ssh "$user" limit "$limit"; ssh_limits_refresh
  echo "Limite de $user: $limit"; pause
}
ssh_banner() {
  need_root || return; local texto
  echo "Banner actual:"; cat /etc/rayopanel-banner.txt 2>/dev/null || echo "(sin banner)"
  read -r -p "Texto del banner SSH: " texto
  [[ -n "$texto" ]] || { pause; return; }
  printf '%s\n' "$texto" > /etc/rayopanel-banner.txt
  if ! grep -q '^Banner ' /etc/ssh/sshd_config 2>/dev/null; then
    cp -a /etc/ssh/sshd_config "/etc/ssh/sshd_config.bak-rayopanel-$(date +%Y%m%d%H%M%S)" 2>/dev/null || true
    echo "Banner /etc/rayopanel-banner.txt" >> /etc/ssh/sshd_config
  fi
  systemctl restart ssh 2>/dev/null || systemctl restart sshd 2>/dev/null || true
  echo "Banner aplicado."; pause
}
ssh_online_vencidos() {
  echo "En linea ahora:"; who 2>/dev/null || true; echo
  echo "Cuentas y dias restantes:"; list_accounts ssh; pause
}
rayopanel_actualizar() {
  need_root || return; local m
  echo "Descargando modulos desde GitHub alfredsito/rayopanel..."
  mkdir -p /opt/rayopanel/modulos
  for m in 00-base 01-cuentas-ssh 02-cuentas-xray 03-menus 04-home 05-funciones; do
    curl -fsSL "https://raw.githubusercontent.com/alfredsito/rayopanel/main/Modulos/$m.sh" -o "/opt/rayopanel/modulos/$m.sh" && echo "OK $m" || echo "FALLO $m"
  done
  echo "Actualizado. Cierra y abre panel."; pause
}
funciones_menu() {
  local op
  while true; do
    section_title "FUNCIONES SSH" "teste, banner, limites"
    menu_row 01 "CREAR USUARIO TESTE" "$GREEN"
    menu_row 02 "CAMBIAR CONTRASENA" "$CYAN"
    menu_row 03 "CAMBIAR LIMITE" "$CYAN"
    menu_row 04 "BANNER SSH" "$AMBER"
    menu_row 05 "EN LINEA Y VENCIDOS" "$VIOLET"
    menu_row 06 "ACTUALIZAR DESDE GITHUB" "$ORANGE"
    menu_row 00 "Volver" "$MUTED"
    echo; read -r -p "Seleccione una opcion: " op
    case "$op" in
      1|01) ssh_teste ;; 2|02) ssh_cambiar_pass ;; 3|03) ssh_cambiar_limite ;;
      4|04) ssh_banner ;; 5|05) ssh_online_vencidos ;; 6|06) rayopanel_actualizar ;;
      0|00) return ;; *) echo "Opcion no valida."; pause ;;
    esac
  done
}
