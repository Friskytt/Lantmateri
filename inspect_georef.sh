#!/bin/bash
# Jamfor skanningens bildproportion mot indexrutans proportion (meter) for nagra blad.
IDX=/mnt/c/lantmateri_data/index
DATA=/mnt/c/lantmateri_data
for blad in J112-4-1 J112-4-2 J112-3-19; do
  tif=$(find "$DATA/harads/$blad" -iname '*.tif' 2>/dev/null | head -1)
  [ -z "$tif" ] && { echo "$blad: ingen tif"; continue; }
  # bildstorlek px
  read pw ph < <(gdalinfo "$tif" 2>/dev/null | awk -F'[ ,]+' '/^Size is/{print $3, $4}')
  # indexrutans envelope (meter, EPSG:3006)
  ext=$(ogrinfo -ro -so -al "$IDX/harads.shp" -where "Bladnummer='$blad'" 2>/dev/null | grep -i Extent)
  env=$(ogrinfo -ro -al "$IDX/harads.shp" -where "Bladnummer='$blad'" -geom=YES 2>/dev/null \
        | grep -iE 'POLYGON' | head -1)
  echo "== $blad =="
  echo "   bild: ${pw} x ${ph} px  (aspect $(awk -v a=$pw -v b=$ph 'BEGIN{printf "%.4f", a/b}'))"
  echo "   $ext"
done
