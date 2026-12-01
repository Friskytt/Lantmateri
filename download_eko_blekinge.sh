#!/bin/bash
# Hamtar Blekinges ekonomiska-kartan-blad (.tif + .tfw). Georefererade (RT90/EPSG:3021).
set -e
BASE=ftp://download-opendata.lantmateriet.se/Ekonomiska_kartan
LIST=/mnt/c/lantmateri_data/index/eko_blekinge.txt
DEST=/mnt/c/lantmateri_data/eko
mkdir -p "$DEST"
n=0 tot=$(wc -l < "$LIST")
while read -r loc; do
  [ -z "$loc" ] && continue
  n=$((n+1))
  sub=$(dirname "$loc")
  mkdir -p "$DEST/$sub"
  tif="$DEST/$loc"
  tfw="${tif%.tif}.tfw"
  [ -f "$tif" ] || curl -s -o "$tif" "$BASE/$loc"
  [ -f "$tfw" ] || curl -s -o "$tfw" "${BASE}/${loc%.tif}.tfw"
  if [ $((n % 25)) -eq 0 ] || [ "$n" -eq "$tot" ]; then echo "[$n/$tot] $loc"; fi
done < "$LIST"
echo "DONE_EKO_DL"
du -sh "$DEST"
find "$DEST" -iname '*.tif' | wc -l
