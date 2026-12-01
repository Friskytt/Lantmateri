#!/bin/bash
set -e
IDX=/mnt/c/lantmateri_data/index
cd "$IDX"
# Blekinge bbox (WGS84), lite marginal
W=14.25; S=55.80; E=16.15; N=56.65

sel () {  # $1=shp  $2=utfil
  ogr2ogr -f CSV /vsistdout/ "$1" -select Bladnummer \
    -spat $W $S $E $N -spat_srs EPSG:4326 2>/dev/null \
    | tail -n +2 | tr -d '"' | sort -u > "$2"
}

sel harads.shp harads_blekinge.txt
sel general.shp general_blekinge.txt

echo "Haradsekonomiska Blekinge-blad: $(wc -l < harads_blekinge.txt)"
head -8 harads_blekinge.txt
echo "..."
echo "Generalstabskartan Blekinge-blad: $(wc -l < general_blekinge.txt)"
cat general_blekinge.txt
