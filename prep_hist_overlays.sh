#!/bin/bash
# Forbereder historiska blad som justerbara overlager:
#  - hornkoordinater (EPSG:4326) ur indexet -> startplacering
#  - nedskalade JPEG-bilder per blad for webb/app-overlay
set -e
IDX=/mnt/c/lantmateri_data/index
DATA=/mnt/c/lantmateri_data
OUT=/mnt/c/lantmateri_data/overlays
DEST=/mnt/c/WinWebb/www/mendys.se/tiles/hist
W=14.25; S=55.80; E=16.15; N=56.65
mkdir -p "$OUT/harads" "$OUT/general" "$DEST/harads" "$DEST/general"

echo "1) Hornkoordinater (4326) for Blekinge-blad ..."
ogr2ogr -f GeoJSON -t_srs EPSG:4326 -spat $W $S $E $N -spat_srs EPSG:4326 \
  "$OUT/harads.geojson" "$IDX/harads.shp" -select Bladnummer,Bladnamn 2>/dev/null
ogr2ogr -f GeoJSON -t_srs EPSG:4326 -spat $W $S $E $N -spat_srs EPSG:4326 \
  "$OUT/general.geojson" "$IDX/general.shp" -select Bladnummer,Bladnamn 2>/dev/null
cp "$OUT/harads.geojson" "$OUT/general.geojson" "$DEST/"

conv () {  # $1=listfil $2=serie(harads/general)
  local list=$1 serie=$2 n=0 tot
  tot=$(wc -l < "$list")
  while read -r blad; do
    [ -z "$blad" ] && continue
    n=$((n+1))
    local tif img
    tif=$(find "$DATA/$serie/$blad" -iname '*.tif' 2>/dev/null | head -1)
    img="$OUT/$serie/$blad.jpg"
    [ -z "$tif" ] && { echo "[$n/$tot] $blad SAKNAR tif"; continue; }
    if [ ! -f "$img" ]; then
      gdal_translate -q -outsize 3000 0 -of JPEG -co QUALITY=85 "$tif" "$img" 2>/dev/null
    fi
    cp "$img" "$DEST/$serie/$blad.jpg"
    echo "[$n/$tot] $blad -> $(du -h "$img" | cut -f1)"
  done < "$list"
}

echo "2) Haradsekonomiska (73) ..."
conv "$IDX/harads_blekinge.txt" harads
echo "3) Generalstabskartan (8) ..."
conv "$IDX/general_blekinge.txt" general

echo "DONE_OVERLAYS"
du -sh "$OUT/harads" "$OUT/general"
find "$OUT" -iname '*.jpg' | wc -l
