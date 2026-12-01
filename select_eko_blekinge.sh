#!/bin/bash
set -e
D=/mnt/c/lantmateri_data/index
# Blekinge bbox (WGS84) -> OGR reprojicerar filtret mot shapefilens EPSG:3021
ogr2ogr -f CSV /vsistdout/ "$D/ekorutor.shp" -select location \
  -spat 14.25 55.80 16.15 56.65 -spat_srs EPSG:4326 2>/dev/null \
  | tail -n +2 | tr -d '"' | sort -u > "$D/eko_blekinge.txt"
echo "Ekonomiska kartan – Blekinge-blad: $(wc -l < "$D/eko_blekinge.txt")"
echo "--- prov ---"; head -6 "$D/eko_blekinge.txt"
echo "--- storrutor som berors ---"
cut -d/ -f1 "$D/eko_blekinge.txt" | sort -u | tr '\n' ' '; echo
