#!/usr/bin/env bash
# Glow Soporte: publica la página de descarga en https://soporte.glowcreativa.com
set -euo pipefail
cd /opt/glow-soporte/servidor
REPO=https://raw.githubusercontent.com/melguerrero1195-collab/glow-soporte/glow/glow-web
REL=https://github.com/melguerrero1195-collab/glow-soporte/releases/download/glow
mkdir -p datos/descargas
curl -fsSL "$REPO/index.html" -o datos/descargas/index.html
curl -fsSL "$REPO/icono.svg"  -o datos/descargas/icono.svg
curl -fsSL "$REL/rustdesk-1.5.5-x86_64.exe" -o datos/descargas/GlowSoporte-Windows.exe.tmp
mv datos/descargas/GlowSoporte-Windows.exe.tmp datos/descargas/GlowSoporte-Windows.exe
ls -la datos/descargas

# Caddy: servir la carpeta de descargas en lugar del 404 final (solo una vez).
if ! grep -q "/srv/descargas" Caddyfile; then
  cp Caddyfile Caddyfile.antes-descargas
  python3 - <<'PY'
p='Caddyfile'; s=open(p).read()
old="\thandle {\n\t\trespond 404\n\t}\n"
assert old in s, "no encontré el bloque 404"
new=("\thandle {\n\t\troot * /srv/descargas\n"
     "\t\t@exe path *.exe\n"
     "\t\theader @exe Content-Disposition \"attachment; filename=GlowSoporte-Windows.exe\"\n"
     "\t\tfile_server\n\t}\n")
open(p,'w').write(s.replace(old,new))
PY
fi
if ! grep -q "/srv/descargas" docker-compose.yml; then
  cp docker-compose.yml docker-compose.yml.antes-descargas
  sed -i 's#      - ./datos/publico:/srv/publico:ro#      - ./datos/publico:/srv/publico:ro\n      - ./datos/descargas:/srv/descargas:ro#' docker-compose.yml
fi
docker compose up -d caddy
sleep 3
curl -s -o /dev/null -w "pagina %{http_code}\n" https://soporte.glowcreativa.com/
curl -s -o /dev/null -w "exe %{http_code} %{size_download}\n" https://soporte.glowcreativa.com/GlowSoporte-Windows.exe
