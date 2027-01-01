# ⚡ RayoPanel v1.0

Panel de control VPS en terminal: SSH, SSL, Xray (VMess/VLESS/Trojan/Shadowsocks), SlowDNS y UDP.

## Instalación (con key)

```bash
wget -4 -O setup https://raw.githubusercontent.com/alfredsito/rayopanel/main/setup && chmod +x setup && sudo ./setup TU-KEY
```

Ubuntu recomendado: 22.04 / 24.04. Abrir el panel con el comando `panel`.

## Estructura modular
- `setup` — instalador con key (un comando).
- `rayopanel` — cargador del panel.
- `Modulos/` — 00-base, 01-cuentas-ssh, 02-cuentas-xray, 03-menus, 04-home.
- `Install/` — instalador y desinstalador.
- `Protocolos/` — instalador de protocolos Fase 1 (SSH, SSL, Xray, SlowDNS, UDP).
- `Sistema/version` — version actual.
