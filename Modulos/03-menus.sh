# ---------- Otros menús ----------
checkuser_menu() {
  section_title "CHECKUSER" "en línea, vencimientos y cuentas"
  echo -e "${B}Sesiones SSH ahora:${R}"; who 2>/dev/null || true; echo
  for t in ssh vmess vless trojan; do echo -e "${CYAN}${t^^}${R}"; list_accounts "$t"; echo; done
  echo -e "${AMBER}Por vencer en 3 días o menos: $(db_soon)${R}"
  echo "Nota: VMess/VLESS en línea requiere estadísticas de Xray; por eso el inicio muestra —."
  pause
}
telegram_send() { # mensaje
  [[ -n "$TG_TOKEN" && -n "$TG_CHAT" ]] || return 1
  curl -fsS --max-time 15 -X POST "https://api.telegram.org/bot${TG_TOKEN}/sendMessage" \
    --data-urlencode "chat_id=${TG_CHAT}" --data-urlencode "text=$1" >/dev/null
}
telegram_menu() {
  local op
  while true; do
    section_title "TELEGRAM NOTIFY" "avisos de vencimiento y pruebas"
    [[ -n "$TG_TOKEN" && -n "$TG_CHAT" ]] && echo -e "Estado: ${GREEN}configurado${R}" || echo -e "Estado: ${AMBER}sin configurar${R}"
    echo
    menu_row 01 "Configurar bot (token y chat ID)" "$VIOLET"
    menu_row 02 "Enviar mensaje de prueba" "$GREEN"
    menu_row 03 "Borrar configuración" "$RED"
    menu_row 00 "Volver" "$MUTED"
    echo; read -r -p "Seleccione una opción: " op
    case "$op" in
      1|01) need_root || continue
        read -r -s -p "Token del bot (no se muestra): " TG_TOKEN; echo
        read -r -p "Chat ID: " TG_CHAT; save_conf && echo -e "${GREEN}Guardado con permisos 600.${R}"; pause ;;
      2|02) telegram_send "⚡ RayoPanel: mensaje de prueba. Tu panel está activo." && echo -e "${GREEN}Mensaje enviado.${R}" || echo -e "${RED}No se pudo enviar. Revisa token/chat ID.${R}"; pause ;;
      3|03) confirm "¿Borrar token y chat ID?" && { TG_TOKEN=""; TG_CHAT=""; save_conf; echo "Borrado."; }; pause ;;
      0|00) return ;;
      *) echo -e "${RED}Opción no válida.${R}"; pause ;;
    esac
  done
}
bot_menu() { # titulo servicio
  section_title "$1" "estado del servicio"
  if systemctl list-unit-files "$2.service" >/dev/null 2>&1 && systemctl cat "$2" >/dev/null 2>&1; then
    systemctl status "$2" --no-pager 2>/dev/null | head -20
  else
    echo -e "${AMBER}Este bot todavía no está instalado en tu VPS.${R}"
    echo "El panel deja el menú listo; el bot se instala en una fase aparte"
    echo "para no meter servicios pesados sin que los pidas."
  fi
  pause
}
extras_menu() {
  local op
  while true; do
    section_title "MENÚ EXTRAS" "respaldo · puertos · registros · dominio"
    menu_row 01 "Respaldo ahora" "$VIOLET"
    menu_row 02 "Ver puertos en escucha" "$CYAN"
    menu_row 03 "Ver registros de un servicio" "$GREEN"
    menu_row 04 "Configurar dominio" "$AMBER"
    menu_row 05 "Limpiar caché y registros viejos" "$RED"
    menu_row 00 "Volver" "$MUTED"
    echo; read -r -p "Seleccione una opción: " op
    case "$op" in
      1|01) need_root || continue; mkdir -p "$BACKUP_DIR"
        local out="$BACKUP_DIR/rayopanel-$(date +%Y%m%d-%H%M%S).tar.gz" cfg; cfg=$(xray_config)
        tar -czf "$out" -C / "${BASE#/}" ${cfg:+"${cfg#/}"} 2>/dev/null && echo -e "${GREEN}Respaldo: $out${R}" || echo -e "${RED}No se pudo crear el respaldo.${R}"; pause ;;
      2|02) ss -tuln 2>/dev/null | head -60; pause ;;
      3|03) local svc; read -r -p "Servicio (xray/haproxy/ssh): " svc
        [[ "$svc" =~ ^[a-zA-Z0-9@_.-]+$ ]] && journalctl -u "$svc" -n 60 --no-pager 2>/dev/null || echo "Servicio no válido."; pause ;;
      4|04) need_root || continue; read -r -p "Dominio (ej. vpn.tudominio.com): " DOMAIN; save_conf && echo -e "${GREEN}Dominio guardado.${R}"; pause ;;
      5|05) need_root || continue; confirm "¿Limpiar caché apt y registros de más de 7 días?" && { apt-get clean 2>/dev/null; journalctl --vacuum-time=7d >/dev/null 2>&1; echo -e "${GREEN}Limpieza hecha.${R}"; }; pause ;;
      0|00) return ;;
      *) echo -e "${RED}Opción no válida.${R}"; pause ;;
    esac
  done
}
panel_vps_menu() {
  local op svc
  while true; do
    section_title "PANEL VPS" "servicios y reinicios con confirmación"
    printf '  XRAY %s · HAPROXY %s · SSH %s · BHTTP %s · HCR %s\n\n' \
      "$(service_on xray && echo ON || echo OFF)" "$(service_on haproxy && echo ON || echo OFF)" \
      "$(ssh_on && echo ON || echo OFF)" "$(port_on 80 && echo ON || echo OFF)" "$(port_on 8880 && echo ON || echo OFF)"
    menu_row 01 "Reiniciar Xray" "$CYAN"
    menu_row 02 "Reiniciar HAProxy" "$VIOLET"
    menu_row 03 "Reiniciar SSH" "$GREEN"
    menu_row 04 "Estado completo de servicios" "$AMBER"
    menu_row 00 "Volver" "$MUTED"
    echo; read -r -p "Seleccione una opción: " op
    case "$op" in
      1|01) svc=xray ;; 2|02) svc=haproxy ;; 3|03) svc=ssh ;;
      4|04) systemctl status xray haproxy ssh --no-pager 2>/dev/null | head -80; pause; continue ;;
      0|00) return ;; *) echo -e "${RED}Opción no válida.${R}"; pause; continue ;;
    esac
    need_root || continue
    if confirm "¿Reiniciar $svc? Las conexiones de ese servicio se cortan un momento."; then
      systemctl restart "$svc" 2>/dev/null || systemctl restart sshd 2>/dev/null
      sleep 1; systemctl is-active "$svc" >/dev/null 2>&1 || systemctl is-active sshd >/dev/null 2>&1 \
        && echo -e "${GREEN}$svc activo.${R}" || echo -e "${RED}$svc no quedó activo; revisa registros en Extras.${R}"
    fi
    pause
  done
}
system_menu() {
  local op
  while true; do
    section_title "SISTEMA & APPS" "actualizar · reiniciar · desinstalar panel"
    menu_row 01 "Información del sistema" "$CYAN"
    menu_row 02 "Actualizar paquetes (apt)" "$GREEN"
    menu_row 03 "Reiniciar el VPS" "$RED"
    menu_row 04 "Desinstalar RayoPanel" "$AMBER"
    menu_row 00 "Volver" "$MUTED"
    echo; read -r -p "Seleccione una opción: " op
    case "$op" in
      1|01) uname -a; echo; df -h /; echo; free -h; pause ;;
      2|02) need_root || continue; confirm "¿Actualizar paquetes ahora?" && { apt-get update && DEBIAN_FRONTEND=noninteractive apt-get upgrade -y; }; pause ;;
      3|03) need_root || continue; confirm "¿Reiniciar el VPS ahora? Se cortará tu conexión." && systemctl reboot; pause ;;
      4|04) need_root || continue
        echo "Se quita el panel y su tarea diaria. NO se borran cuentas ni servicios."
        if confirm "¿Desinstalar RayoPanel y conservar datos en $BASE?"; then
          rm -f /usr/local/bin/panel /etc/cron.d/rayopanel
          echo -e "${GREEN}Panel desinstalado. Datos conservados en $BASE.${R}"; exit 0
        fi; pause ;;
      0|00) return ;;
      *) echo -e "${RED}Opción no válida.${R}"; pause ;;
    esac
  done
}
