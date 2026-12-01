#!/bin/bash
# Bygger om vektor-topo för kustkommuner med havklipp (hav längre än 1 km från land/öar bort) och publicerar
# som <id>_topo_h1.pmtiles + <id>_labels_h1.pmtiles (nya namn: /kartor får cachas ett dygn i webbläsaren, så
# samma namn skulle blanda gammalt och nytt). I <id>.json ändras BARA topo.url/labels/bytes – flygfoto,
# skuggning m.m. lämnas orörda. Gamla filer ligger kvar i webbroten; kopia av json som .fore-havklipp.json.
#   build_topo10_havklipp.sh <gränsfil.osm> "id|OSM-namn" ["id|OSM-namn" …]
set -uo pipefail
cd "$(dirname "$0")"
GRANS="$(realpath "$1")"; shift
OUT="/mnt/f/SPARA/Kartprogram/tiles"
WEB="/mnt/c/WinWebb/www/skaneland.nu/tiles/kommun"
URL="https://skaneland.nu/tiles/kommun"
for kk in "$@"; do
  K="${kk%%|*}"; N="${kk#*|}"
  if ! bash build_topo10_kommun.sh "$K" "$N" "$GRANS" < /dev/null; then echo "!!! $K MISSLYCKADES"; continue; fi
  [ -f "$OUT/$K.fore-havklipp.json" ] || cp -f "$WEB/$K.json" "$OUT/$K.fore-havklipp.json"
  for s in topo labels; do
    cp -f "$OUT/${K}_$s.pmtiles" "$WEB/${K}_${s}_h1.pmtiles.tmp" && mv -f "$WEB/${K}_${s}_h1.pmtiles.tmp" "$WEB/${K}_${s}_h1.pmtiles"
  done
  python3 -I - "$WEB" "$URL" "$K" <<'PY'
import json, os, sys
web, url, k = sys.argv[1:]
p = os.path.join(web, k + ".json")
d = json.load(open(p, encoding="utf-8"))
old = d["topo"].get("bytes") or 0
d["topo"]["url"] = f"{url}/{k}_topo_h1.pmtiles"
d["topo"]["labels"] = f"{url}/{k}_labels_h1.pmtiles"
d["topo"]["bytes"] = sum(os.path.getsize(os.path.join(web, f"{k}_{s}_h1.pmtiles")) for s in ("topo", "labels"))
tmp = p + ".tmp"
with open(tmp, "w", encoding="utf-8") as f:
    json.dump(d, f, ensure_ascii=False, indent=2)
os.replace(tmp, p)
print(f"[publicerad] {k}: {old/1e6:.1f} → {d['topo']['bytes']/1e6:.1f} MB")
PY
  rm -f "$HOME/build_topo/$K"/*.geojsons
done
