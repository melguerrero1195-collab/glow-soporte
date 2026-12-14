#!/usr/bin/env bash
# Glow Soporte: publica la página de descarga en https://soporte.glowcreativa.com
# Uso: SHA_EXE=<huella> [SHA_MAC_CHIP=<huella>] [SHA_MAC_INTEL=<huella>] [REF=<commit>] bash publicar.sh
# Cada instalador se publica solo si su huella coincide con la revisada.
set -euo pipefail
cd /opt/glow-soporte/servidor
REF=${REF:-glow}
REPO=https://raw.githubusercontent.com/melguerrero1195-collab/glow-soporte/$REF/glow-web
REL=https://github.com/melguerrero1195-collab/glow-soporte/releases/download/glow
SHA_EXE=${SHA_EXE:-8a6d3f7c3be3373717af6e162e045053c9d496b98819b5703e282b055aac3082}
SHA_MAC_CHIP=${SHA_MAC_CHIP:-}
SHA_MAC_INTEL=${SHA_MAC_INTEL:-}
umask 022
D=datos/descargas
mkdir -p $D

# descargar <archivo en GitHub> <nombre publicado> <huella>
descargar() {
  curl -fsSL "$REL/$1" -o "$D/$2.tmp"
  if ! echo "$3  $D/$2.tmp" | sha256sum -c - >/dev/null; then
    rm -f "$D/$2.tmp"; echo "La huella de $2 no coincide: no lo publico."; exit 1
  fi
  mv "$D/$2.tmp" "$D/$2"
  echo "$3  $2" >> $D/SHA256SUMS.txt.tmp
  echo "ok $2"
}

rm -f $D/SHA256SUMS.txt.tmp
descargar rustdesk-1.5.5-x86_64.exe GlowSoporte-Windows.exe "$SHA_EXE"
[ -n "$SHA_MAC_CHIP" ]  && descargar rustdesk-1.5.5-aarch64.dmg GlowSoporte-Mac.dmg "$SHA_MAC_CHIP"
[ -n "$SHA_MAC_INTEL" ] && descargar rustdesk-1.5.5-x86_64.dmg GlowSoporte-Mac-Intel.dmg "$SHA_MAC_INTEL"
mv $D/SHA256SUMS.txt.tmp $D/SHA256SUMS.txt

curl -fsSL "$REPO/icono.svg"  -o $D/icono.svg
curl -fsSL "$REPO/index.html" -o $D/index.html.plantilla

# Arma la página según los instaladores publicados.
SHA_MAC_CHIP="$SHA_MAC_CHIP" SHA_MAC_INTEL="$SHA_MAC_INTEL" python3 - <<'PY'
import os, re
D='datos/descargas'
s=open(D+'/index.html.plantilla').read()
def mb(f): return f"{round(os.path.getsize(os.path.join(D,f))/1048576)} MB"
def quitar(s, marca):
    return re.sub(r'<!--%s-INICIO-->.*?<!--%s-FIN-->\n?' % (marca, marca), '', s, flags=re.S)
def dejar(s, marca):
    return s.replace('<!--%s-INICIO-->\n' % marca, '').replace('<!--%s-FIN-->\n' % marca, '')
chip=bool(os.environ.get('SHA_MAC_CHIP')); intel=bool(os.environ.get('SHA_MAC_INTEL'))
s=s.replace('{{TAM_EXE}}', mb('GlowSoporte-Windows.exe'))
if chip or intel:
    s=dejar(quitar(s,'PRONTO'),'PASOSMAC'); s=dejar(s,'MAC')
    principal='GlowSoporte-Mac.dmg' if chip else 'GlowSoporte-Mac-Intel.dmg'
    s=s.replace('{{URL_MAC_CHIP}}','/'+principal).replace('{{TAM_MAC_CHIP}}', mb(principal))
    s=s.replace('{{NOTA_MAC}}', 'Mac con chip Apple (M1, M2, M3, M4)' if chip else 'Mac con chip Apple o Intel, macOS 12 o más nuevo')
    if chip and intel:
        s=dejar(s,'INTEL').replace('{{TAM_MAC_INTEL}}', mb('GlowSoporte-Mac-Intel.dmg'))
    else:
        s=quitar(s,'INTEL')
    s=quitar(s,'ROSETTA') if chip else dejar(s,'ROSETTA')
else:
    s=dejar(quitar(quitar(s,'MAC'),'PASOSMAC'),'PRONTO')
nombres={'GlowSoporte-Windows.exe':'Windows','GlowSoporte-Mac.dmg':'Mac','GlowSoporte-Mac-Intel.dmg':'Mac Intel'}
lineas=[]
for l in open(D+'/SHA256SUMS.txt'):
    h,f=l.split()
    lineas.append(f'{nombres[f]}: <code>{h}</code>')
s=s.replace('{{HUELLAS}}','<br>'.join(lineas))
assert '{{' not in s and '<!--' not in s, 'quedó una marca sin resolver'
open(D+'/index.html.tmp','w').write(s)
PY
mv $D/index.html.tmp $D/index.html
rm -f $D/index.html.plantilla
ls -la $D

curl -s -o /dev/null -w "pagina %{http_code}\n" https://soporte.glowcreativa.com/
for f in GlowSoporte-Windows.exe GlowSoporte-Mac.dmg GlowSoporte-Mac-Intel.dmg; do
  [ -f "$D/$f" ] && curl -s -o /dev/null -w "$f %{http_code} %{size_download}\n" "https://soporte.glowcreativa.com/$f"
done
exit 0
