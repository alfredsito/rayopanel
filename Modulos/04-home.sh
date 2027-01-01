# ---------- Home limpio v1.1 ----------
control_usuarios_menu() {
  local op
  while true; do
    section_title "CONTROL USUARIOS" "SSH / SSL / VMess / VLESS / Trojan"
    menu_row 01 "SSH & OVPN" "$CYAN"
    menu_row 02 "VMESS" "$CYAN"
    menu_row 03 "VLESS" "$CYAN"
    menu_row 04 "TROJAN" "$CYAN"
    menu_row 05 "CHECKUSER" "$GREEN"
    menu_row 06 "FUNCIONES SSH" "$AMBER"
    menu_row 00 "Volver" "$MUTED"
    echo; read -r -p "Seleccione una opción: " op
    case "$op" in
      1|01) ssh_ovpn_menu ;; 2|02) account_menu vmess "VMESS" ;;
      3|03) account_menu vless "VLESS" ;; 4|04) account_menu trojan "TROJAN" ;;
      5|05) checkuser_menu ;; 6|06) funciones_menu ;; 0|00) return ;;
      *) echo -e "${RED}Opción no válida.${R}"; pause ;;
    esac
  done
}
optimizar_menu() {
  local op
  while true; do
    section_title "OPTIMIZAR VPS" "limpieza segura, sin tocar tus túneles"
    echo -e "Estado: $([[ "$OPTIMIZE" == on ]] && echo "${GREEN}[ON]${R}" || echo "${AMBER}[OFF]${R}")"
    echo "Limpia caché de paquetes y registros de más de 7 días."
    echo "No borra cuentas, no cambia puertos y no reinicia servicios."
    echo
    menu_row 01 "Optimizar ahora" "$GREEN"
    menu_row 02 "Activar / desactivar optimización" "$AMBER"
    menu_row 00 "Volver" "$MUTED"
    echo; read -r -p "Seleccione una opción: " op
    case "$op" in
      1|01) need_root || continue
        if confirm "¿Optimizar ahora?"; then
          echo "Antes:"; df -h / | awk 'NR==2{print "  Disco libre:",$4}'; free -m | awk 'NR==2{print "  RAM libre:",$7" MB"}'
          apt-get clean 2>/dev/null || true; journalctl --vacuum-time=7d >/dev/null 2>&1 || true
          echo "Después:"; df -h / | awk 'NR==2{print "  Disco libre:",$4}'; free -m | awk 'NR==2{print "  RAM libre:",$7" MB"}'
          echo -e "${GREEN}Optimización hecha.${R}"
        fi; pause ;;
      2|02) need_root || continue
        [[ "$OPTIMIZE" == on ]] && OPTIMIZE=off || OPTIMIZE=on; save_conf
        echo "Optimización: $OPTIMIZE"; pause ;;
      0|00) return ;;
      *) echo -e "${RED}Opción no válida.${R}"; pause ;;
    esac
  done
}
contador_menu() {
  local op
  while true; do
    section_title "CONTADOR ONLINE USERS" "usuarios en línea y vencimientos"
    echo -e "Estado: $([[ "$ONLINE_COUNTER" == on ]] && echo "${GREEN}[ON]${R}" || echo "${AMBER}[OFF]${R}")"
    echo
    menu_row 01 "Ver usuarios en línea (CheckUser)" "$GREEN"
    menu_row 02 "Activar / desactivar contador" "$AMBER"
    menu_row 00 "Volver" "$MUTED"
    echo; read -r -p "Seleccione una opción: " op
    case "$op" in
      1|01) checkuser_menu ;;
      2|02) need_root || continue
        [[ "$ONLINE_COUNTER" == on ]] && ONLINE_COUNTER=off || ONLINE_COUNTER=on; save_conf
        echo "Contador: $ONLINE_COUNTER"; pause ;;
      0|00) return ;;
      *) echo -e "${RED}Opción no válida.${R}"; pause ;;
    esac
  done
}
autoiniciar_menu() {
  local op f=/etc/profile.d/rayopanel.sh
  while true; do
    section_title "AUTOINICIAR SCRIPT" "abrir RayoPanel al entrar por SSH como root"
    echo -e "Estado: $([[ "$AUTOSTART" == on ]] && echo "${GREEN}[ON]${R}" || echo "${AMBER}[OFF]${R}")"
    echo "Al salir del panel seguirás en la terminal normal."
    echo
    menu_row 01 "Activar autoinicio" "$GREEN"
    menu_row 02 "Desactivar autoinicio" "$AMBER"
    menu_row 00 "Volver" "$MUTED"
    echo; read -r -p "Seleccione una opción: " op
    case "$op" in
      1|01) need_root || continue
        cat > "$f" <<'EOS'
if [ -t 0 ] && [ "$(id -u)" = "0" ] && [ -z "${RAYOPANEL_AUTOSTARTED:-}" ] && [ -x /usr/local/bin/panel ]; then
  export RAYOPANEL_AUTOSTARTED=1
  /usr/local/bin/panel
fi
EOS
        AUTOSTART=on; save_conf; echo -e "${GREEN}Autoinicio activado para la próxima entrada SSH.${R}"; pause ;;
      2|02) need_root || continue; rm -f "$f"; AUTOSTART=off; save_conf
        echo -e "${AMBER}Autoinicio desactivado.${R}"; pause ;;
      0|00) return ;;
      *) echo -e "${RED}Opción no válida.${R}"; pause ;;
    esac
  done
}
protocolos_menu() {
  local op script=/opt/rayopanel/protocolos/install-protocolos.sh
  while true; do
    section_title "INSTALADOR DE PROTOCOLOS" "Fase 1"
    printf ' SSH:%s SSL443:%s XRAY:%s UDP7300:%s\n' "$(ssh_on && echo ON || echo OFF)" "$(port_on 443 && echo ON || echo OFF)" "$(service_on xray && echo ON || echo OFF)" "$(port_on 7300 && echo ON || echo OFF)"
    printf ' BHTTP:%s HCR:%s SlowDNS53:%s\n\n' "$(port_on 80 && echo ON || echo OFF)" "$(port_on 8880 && echo ON || echo OFF)" "$(port_on 53 && echo ON || echo OFF)"
    menu_row 01 "INSTALAR PROTOCOLOS" "$GREEN"
    echo "      SSH+SSL, Xray, SlowDNS, UDP"
    menu_row 02 "VER PLAN (sin instalar)" "$CYAN"
    menu_row 03 "ESTADO Y PUERTOS" "$AMBER"
    menu_row 04 "DESINSTALAR PROTOCOLOS" "$RED"
    menu_row 05 "Panel VPS / Extras / Bots" "$VIOLET"
    menu_row 00 "Volver" "$MUTED"
    echo; read -r -p "Seleccione una opcion: " op
    case "$op" in
      1|01)
        if [[ ! -f "$script" ]]; then
          mkdir -p /opt/rayopanel/protocolos
          curl -fsSL https://raw.githubusercontent.com/alfredsito/rayopanel/main/Protocolos/install-protocolos.sh -o "$script" || wget -qO "$script" https://raw.githubusercontent.com/alfredsito/rayopanel/main/Protocolos/install-protocolos.sh
        fi
        if confirm "Instalar protocolos Fase 1 en este VPS?"; then bash "$script"; fi
        pause ;;
      2|02)
        [[ -f "$script" ]] && bash "$script" --dry-run || echo "Instalador no encontrado. Usa la opcion 01."
        pause ;;
      3|03)
        ss -tulpn 2>/dev/null | grep -E ':(22|53|80|443|2053|7300|8080|8388|8443|8880) ' || echo "Sin puertos de protocolos activos."
        pause ;;
      4|04)
        if [[ -f /opt/rayopanel/protocolos/uninstall-protocolos.sh ]]; then bash /opt/rayopanel/protocolos/uninstall-protocolos.sh; else echo "Desinstalador no encontrado."; fi
        pause ;;
      5|05) panel_vps_menu ;;
      0|00) return ;;
      *) echo -e "${RED}Opcion no valida.${R}"; pause ;;
    esac
  done
}
update_remove_menu() {
  local op
  while true; do
    section_title "UPDATE / REMOVE" "actualizar o quitar RayoPanel"
    echo "Versión actual: $VERSION"
    echo "Para actualizar: sube el ZIP nuevo, descomprime y ejecuta sudo bash install.sh"
    echo "Tus cuentas y configuración se conservan."
    echo
    menu_row 01 "Sistema & Apps" "$AMBER"
    menu_row 02 "Desinstalar RayoPanel" "$RED"
    menu_row 00 "Volver" "$MUTED"
    echo; read -r -p "Seleccione una opción: " op
    case "$op" in
      1|01) system_menu ;;
      2|02) need_root || continue
        echo "Se quita el panel, su tarea diaria y el autoinicio. NO se borran cuentas ni servicios."
        if confirm "¿Desinstalar RayoPanel y conservar datos en $BASE?"; then
          rm -f /usr/local/bin/panel /etc/cron.d/rayopanel /etc/profile.d/rayopanel.sh
          echo -e "${GREEN}Panel desinstalado. Datos conservados en $BASE.${R}"; exit 0
        fi; pause ;;
      0|00) return ;;
      *) echo -e "${RED}Opción no válida.${R}"; pause ;;
    esac
  done
}

check_expired() {
  ensure_files; load_conf; local now; now=$(today_epoch); local changed=0
  while IFS=$'\t' read -r t u exp limit status secret created; do
    [[ "$status" == "activa" ]] || continue
    local end; end=$(date -d "$exp" +%s 2>/dev/null || echo "$now")
    if (( end < now )); then
      case "$t" in
        ssh) usermod -L "$u" 2>/dev/null || true ;;
        vmess|vless|trojan) xray_edit remove "$t" "$u" "$secret" >/dev/null 2>&1 || true ;;
      esac
      db_update_field "$t" "$u" status vencida; changed=1
      telegram_send "⚡ RayoPanel: la cuenta $u ($t) venció el $exp y fue bloqueada." || true
    fi
  done < "$DB"
  ssh_limits_refresh
  [[ $changed -eq 1 ]] && echo "Cuentas vencidas bloqueadas." || echo "Sin cuentas vencidas."
}
main() {
  ensure_files; load_conf
  if [[ $DEMO -eq 1 ]]; then dashboard; printf 'Seleccione una opción: \n'; return; fi
  local op
  while true; do
    dashboard
    read -r -p "Seleccione una opción: " op || exit 0
    echo -e "${MUTED}En submenús: Telegram · Extras · Panel VPS · WhatsApp · Sistema${R}"
    case "$op" in
      1|01) control_usuarios_menu ;;
      2|02) optimizar_menu ;;
      3|03) contador_menu ;;
      4|04) autoiniciar_menu ;;
      5|05) protocolos_menu ;;
      6|06) update_remove_menu ;;
      0|00|x|X) echo -e "${GREEN}Hasta luego, Alfred.${R}"; exit 0 ;;
      *) echo -e "${RED}Opción no válida.${R}"; pause ;;
    esac
  done
}
case "${1:-}" in
  --version) echo "RayoPanel $VERSION" ;;
  --check-expired) check_expired ;;
  --help|-h) echo "Uso: panel [--demo|--check-expired|--version]" ;;
  *) main ;;
esac
