#!/usr/bin/env bash
# Quita SOLO lo instalado por la Fase 1. Conserva el panel, las cuentas
# del panel y los respaldos en /opt/rayopanel/backups.
set -u
[[ $EUID -eq 0 ]] || { echo "Ejecuta como root: sudo bash uninstall-protocolos.sh"; exit 1; }
echo "Se quitarán: Xray, SSH-SSL (stunnel RayoPanel), SlowDNS/DNSTT y UDPGW."
echo "Se conserva: panel RayoPanel, cuentas del panel, SSH del sistema y respaldos."
read -r -p "¿Seguro? Escribe SI: " r
[[ "$r" == "SI" ]] || { echo "Cancelado."; exit 0; }

for svc in xray rayopanel-dnstt rayopanel-udpgw; do
  systemctl disable --now "$svc" >/dev/null 2>&1 || true
  rm -f "/etc/systemd/system/$svc.service"
done
systemctl daemon-reload
rm -f /etc/stunnel/rayopanel-ssh-ssl.conf
systemctl restart stunnel4 >/dev/null 2>&1 || true
rm -f /usr/local/bin/xray /usr/local/bin/dnstt-server /usr/local/bin/badvpn-udpgw
rm -rf /usr/local/share/xray
echo "✅ Protocolos de Fase 1 quitados."
echo "Quedan en el servidor: /usr/local/etc/xray/config.json (cuentas Xray),"
echo "/etc/rayopanel (certificados y claves DNSTT) y /opt/rayopanel (panel y respaldos)."
echo "Bórralos a mano solo si ya no los necesitas."
