#!/bin/bash
IDX=/mnt/c/lantmateri_data/index
ORTO="/mnt/c/Privat/Projekt/Kartor/GIS/Historiska ortofoton"
echo "===== EKONOMISKA: ar-fordelning (Blekinge-blad ur EkoRutor) ====="
ogr2ogr -f CSV /vsistdout/ "$IDX/ekorutor.shp" -select "location" -sql \
  "SELECT \"år\" AS ar FROM ekorutor" -spat 14.25 55.80 16.15 56.65 -spat_srs EPSG:4326 2>/dev/null \
  | tail -n +2 | sort | uniq -c | sort -rn | head -20

echo
echo "===== ORTOFOTO: ar ur tif-filnamn ====="
find "$ORTO" -iname '*.tif' -printf '%f\n' | grep -oE '(18|19|20)[0-9]{2}' | sort | uniq -c | sort -rn

echo
echo "===== GENERALSTABSKARTAN: filnamn + ev. TIFF-datum ====="
ls "/mnt/c/lantmateri_data/general" | head -3
GT=$(find /mnt/c/lantmateri_data/general -iname '*.tif' | head -1)
echo "prov: $GT"
gdalinfo "$GT" 2>/dev/null | grep -iE 'DATETIME|DATE|YEAR|TIFFTAG' | head

echo
echo "===== HARADSEKONOMISKA: index-falt ====="
ogrinfo -so -al "$IDX/harads.shp" 2>/dev/null | grep -iE ': String|: Integer|: Real'
