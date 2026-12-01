#!/bin/bash
set -e
D=/mnt/c/lantmateri_data/index
S="ftp://download-opendata.lantmateriet.se/Ekonomiska_kartan/Bladindelningskartor/Shape"
for ext in shp shx dbf prj; do
  curl -s -o "$D/ekorutor.$ext" "$S/EkoRutor.$ext"
done
echo "=== prj ==="
cat "$D/ekorutor.prj"; echo
echo "=== attribut + antal ==="
ogrinfo -so -al "$D/ekorutor.shp" 2>/dev/null | grep -iE "Feature Count|Extent|: String|: Integer|: Real"
echo "=== exempel-rader (forsta feature alla falt) ==="
ogrinfo -al "$D/ekorutor.shp" 2>/dev/null | sed -n '/OGRFeature/,/POLYGON/p' | head -20
