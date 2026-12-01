#!/bin/bash
set -e
BASE=ftp://download-opendata.lantmateriet.se
IDX=/mnt/c/lantmateri_data/index
mkdir -p "$IDX"
cd "$IDX"

HAR="$BASE/Haradsekonomiska_kartan/H%C3%A4radsekonomiska_Kartan_S%C3%B6dra"
GEN="$BASE/Generalstabskartan/Generalstabskartan_S%C3%B6dra"

echo "1) Hamtar indexfiler ..."
for ext in shp shx dbf prj; do
  curl -s -o "harads.$ext" "$HAR/H%C3%A4radsekonomiska_kartan_s%C3%B6dra.$ext"
  curl -s -o "general.$ext" "$GEN/Generalstabskartan_S%C3%B6dra.$ext"
done
ls -la

echo
echo "2) Attribut (Haradsekonomiska) ==="
ogrinfo -so -al harads.shp 2>/dev/null | grep -iE 'Feature Count|Extent|: String|: Integer|: Real|Geometry' | head -20
echo
echo "   Ex-rader:"
ogrinfo -al harads.shp 2>/dev/null | grep -iE 'Kartserie|Bladnummer|Bladnamn' | head -9

echo
echo "3) Attribut (Generalstabskartan) ==="
ogrinfo -so -al general.shp 2>/dev/null | grep -iE 'Feature Count|Extent|: String|: Integer|: Real|Geometry' | head -20
echo
echo "   Ex-rader:"
ogrinfo -al general.shp 2>/dev/null | grep -iE 'Kartserie|Bladnummer|Bladnamn' | head -9
