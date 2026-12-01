#!/bin/bash
# Bygger + publicerar vektor-topo för alla kommuner i en lista (id|OSM-namn|Visningsnamn).
# Varje kommun publiceras direkt när den är klar (pmtiles + <id>.json i webbroten),
# så användarna kan ladda ner den medan resten byggs. Redan publicerade hoppas över.
#   build_topo10_lista.sh <lista.txt> <gränsfil.osm>
#   t.ex.  build_topo10_lista.sh syd_kommuner.txt syd_kommuner.osm
# Skapa listan med make_kommunlista.sh.
set -uo pipefail
cd "$(dirname "$0")"
LISTA="$(realpath "$1")"; GRANS="$(realpath "$2")"
OUT="/mnt/f/SPARA/Kartprogram/tiles"
WEB="/mnt/c/WinWebb/www/skaneland.nu/tiles/kommun"
URL="https://skaneland.nu/tiles/kommun"
ok=0; fel=(); hopp=0

while IFS='|' read -r K OSMNAMN NAMN; do
  [ -z "$K" ] && continue
  if [ -f "$WEB/$K.json" ]; then hopp=$((hopp+1)); continue; fi
  if ! bash build_topo10_kommun.sh "$K" "$OSMNAMN" "$GRANS" < /dev/null; then
    echo "!!! $K MISSLYCKADES"; fel+=("$K"); continue
  fi
  cp -f "$OUT/${K}_topo.pmtiles" "$OUT/${K}_labels.pmtiles" "$WEB/"
  python3 -I - "$WEB" "$URL" "$K" "$NAMN" <<'PY'
import json, os, sys
web, url, k, namn = sys.argv[1:]
b = sum(os.path.getsize(os.path.join(web, f"{k}_{s}.pmtiles")) for s in ("topo", "labels"))
d = {"id": k, "name": namn, "topo": {"url": f"{url}/{k}_topo.pmtiles", "labels": f"{url}/{k}_labels.pmtiles", "bytes": b}}
with open(os.path.join(web, k + ".json"), "w", encoding="utf-8") as f:
    json.dump(d, f, ensure_ascii=False, indent=2)
print(f"[publicerad] {k}.json  {b/1e6:.1f} MB")
PY
  # mellanfilerna (geojsons) tar mycket plats – behåll bara pmtiles
  rm -f "$HOME/build_topo/$K"/*.geojsons
  ok=$((ok+1))
done < "$LISTA"

echo "=== KLART: $ok byggda, $hopp redan publicerade, ${#fel[@]} fel ${fel[*]:-}"
