#!/bin/bash
# Klipper stora överlagren (ekonomiska, ortofoto) per kommun mot KOMMUNENS POLYGON
# (--region) + z12-16. Exakt form, minst storlek, inget lag-zoom-spill.
set -e
PMT=$HOME/pmtiles
SRC=/mnt/c/lantmateri_data
GEO=/mnt/c/lantmateri_data/index/kommun_geo
DEST=/mnt/c/WinWebb/www/mendys.se/tiles/kommun
mkdir -p "$DEST"
KOMMUNER="olofstrom solvesborg karlshamn ronneby karlskrona"

extract () { # $1=src $2=ut $3=regionfil
  if [ -f "$1" ] && [ -f "$3" ]; then
    "$PMT" extract "$1" "$2" --region="$3" --minzoom 12 --maxzoom 16 -q 2>/dev/null || echo "   (tomt/utanfor: $2)"
  fi
}

for n in $KOMMUNER; do
  echo "=== $n ==="
  extract "$SRC/ekonomiska_blekinge.pmtiles" "$DEST/${n}_ekonomiska.pmtiles" "$GEO/$n.geojson"
  extract "$SRC/ortofoto_blekinge.pmtiles"   "$DEST/${n}_ortofoto.pmtiles"   "$GEO/$n.geojson"
done
echo "DONE_SPLITS"
ls -la --block-size=M "$DEST"/*_ekonomiska.pmtiles "$DEST"/*_ortofoto.pmtiles 2>/dev/null
