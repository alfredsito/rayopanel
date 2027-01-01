#!/usr/bin/env bash
# Desinstala RayoPanel conservando datos, cuentas y servicios.
set -eu
if [[ ${EUID:-$(id -u)} -ne 0 ]]; then echo "Ejecuta como root: sudo bash uninstall.sh"; exit 1; fi
rm -f /usr/local/bin/panel /etc/cron.d/rayopanel
echo "RayoPanel desinstalado."
echo "Datos conservados en /opt/rayopanel. Cuentas y servicios no se tocaron."
