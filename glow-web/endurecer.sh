#!/usr/bin/env bash
# Glow Soporte: endurece la web y el host sin reiniciar hbbs/hbbr (no corta sesiones remotas).
set -euo pipefail
cd /opt/glow-soporte/servidor
TS=$(date +%Y%m%d-%H%M%S)
cp Caddyfile "Caddyfile.antes-$TS"; cp docker-compose.yml "docker-compose.yml.antes-$TS"

# 1) Caddy: tiempos límite, encabezados de seguridad, ocultar archivos ocultos/temporales.
python3 - <<'PY'
p='Caddyfile'; s=open(p).read()
if 'read_header' not in s:
    s=s.replace("{\n\tadmin off\n}","{\n\tadmin off\n\tservers {\n\t\ttimeouts {\n\t\t\tread_header 10s\n\t\t\tread_body 15s\n\t\t}\n\t}\n}",1)
if 'Strict-Transport-Security' not in s:
    s=s.replace("\theader -Server\n",
      "\theader {\n\t\t-Server\n\t\tStrict-Transport-Security \"max-age=31536000\"\n\t\tX-Content-Type-Options nosniff\n\t\tX-Frame-Options DENY\n\t\tReferrer-Policy no-referrer\n\t\tContent-Security-Policy \"default-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; frame-ancestors 'none'; base-uri 'none'; form-action 'none'\"\n\t}\n",1)
if 'hide .*' not in s:
    s=s.replace("\t\theader @exe Content-Disposition \"attachment; filename=GlowSoporte-Windows.exe\"\n\t\tfile_server\n",
      "\t\theader @exe Content-Disposition \"attachment; filename=GlowSoporte-Windows.exe\"\n\t\tfile_server {\n\t\t\thide .* *.tmp\n\t\t}\n",1)
open(p,'w').write(s)
PY
docker run --rm -v "$PWD/Caddyfile:/etc/caddy/Caddyfile:ro" -e GLOW_HOST=example.com caddy:2.10-alpine caddy validate --config /etc/caddy/Caddyfile >/dev/null 2>&1 && echo "Caddyfile valido" || { echo "Caddyfile invalido, lo regreso"; cp "Caddyfile.antes-$TS" Caddyfile; exit 1; }

# 2) Bitácora: menos peticiones por minuto por IP.
grep -q BITACORA_LIMITE_MINUTO docker-compose.yml || sed -i 's#      TELEGRAM_CHAT_ID: ${TELEGRAM_CHAT_ID:-}#      TELEGRAM_CHAT_ID: ${TELEGRAM_CHAT_ID:-}\n      BITACORA_LIMITE_MINUTO: "120"#' docker-compose.yml

# 3) Solo se recrean caddy y bitacora (hbbs/hbbr no se tocan).
docker compose up -d --no-deps caddy bitacora
# Caddy lee el Caddyfile solo al arrancar (admin off): se reinicia solo Caddy.
docker compose restart caddy
sleep 4
code=$(curl -s -o /dev/null -w "%{http_code}" https://soporte.glowcreativa.com/ || true)
if [ "$code" != "200" ]; then
  echo "La pagina respondio $code, regreso la configuracion anterior"
  cp "Caddyfile.antes-$TS" Caddyfile; cp "docker-compose.yml.antes-$TS" docker-compose.yml
  docker compose up -d --no-deps caddy bitacora; exit 1
fi
echo "pagina 200"
{ curl -sI https://soporte.glowcreativa.com/ | grep -ci "strict-transport-security" || true; } | sed 's/^/encabezados /'

# 4) Docker: si Docker se actualiza, los contenedores siguen vivos (no se cortan sesiones).
if [ ! -f /etc/docker/daemon.json ]; then
  echo '{ "live-restore": true }' > /etc/docker/daemon.json
  systemctl reload docker && echo "docker live-restore"
fi

# 5) Respaldos: solo root puede leerlos.
grep -q '^umask 077' scripts/respaldar.sh || sed -i '0,/^set -euo pipefail/s//set -euo pipefail\numask 077/' scripts/respaldar.sh
chmod 700 respaldos; chmod 600 respaldos/* 2>/dev/null || true
echo "respaldos 700"
docker compose ps --format '{{.Service}} {{.Status}}'
