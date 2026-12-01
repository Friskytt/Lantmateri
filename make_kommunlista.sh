#!/bin/bash
# Skapar kommunlista (id|OSM-namn|Visningsnamn) för angivna län ur en OSM-gränsfil.
#   make_kommunlista.sh <gränsfil.osm> <utfil.txt> <länkod>...
#   t.ex.  make_kommunlista.sh syd_kommuner.osm syd_kommuner.txt M G H F
set -euo pipefail
cd "$(dirname "$0")"
export OSM_USE_CUSTOM_INDEXING=NO   # Overpass "out skel qt" ger osorterade nod-id
GRANS="$1"; UT="$2"; shift 2
ogrinfo -ro -q "$GRANS" -sql "SELECT name FROM multipolygons WHERE admin_level='7'" 2>/dev/null \
  | sed -n 's/^ *name (String) = //p' | sort > /tmp/osmnamn.txt
echo "$(wc -l < /tmp/osmnamn.txt) OSM-kommuner i $GRANS"
python3 -I make_kommunlista.py /mnt/c/WinWebb/www/skaneland.nu/tiles/manifest.json /tmp/osmnamn.txt "$@" > "$UT"
echo "$(wc -l < "$UT") kommuner -> $UT"
