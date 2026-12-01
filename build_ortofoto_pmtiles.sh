#!/bin/bash
# Historiskt ortofoto (västra Blekinge) -> överlager (PMTiles).
# Bygger FÄRSK VRT från befintliga tif (mosaik.vrt har inaktuella sökvägar).
# Tif = SWEREF99TM/EPSG:3006 (.tfw), gråskala. -dstalpha = transparent där foto saknas.
set -e
SRCDIR="/mnt/c/Privat/Projekt/Kartor/GIS/Historiska ortofoton"
WORK=$HOME/orto_build
DEST=/mnt/c/WinWebb/www/mendys.se/tiles/hist
OUT=/mnt/c/lantmateri_data
PMT=$HOME/pmtiles
D=$(dirname "$0")
rm -rf "$WORK"; mkdir -p "$WORK/vrt"

echo "1) Per-blad VRT med SRS EPSG:3006 (från befintliga tif) ..."
n=0
find "$SRCDIR" -iname '*.tif' | while read -r tif; do
  b=$(basename "$tif" | tr ' ' '_').vrt
  gdal_translate -q -of VRT -a_srs EPSG:3006 "$tif" "$WORK/vrt/$b" 2>/dev/null || echo "   skip: $tif"
  n=$((n+1)); if [ $((n%50)) -eq 0 ]; then echo "   $n"; fi
done
ls "$WORK"/vrt/*.vrt > "$WORK/list.txt"
echo "   VRT: $(wc -l < "$WORK/list.txt")"

echo "2) Mosaik-VRT ..."
gdalbuildvrt -q -input_file_list "$WORK/list.txt" "$WORK/orto3006.vrt"

echo "3) Warp -> EPSG:3857 (VRT, alfa) ..."
gdalwarp -q -t_srs EPSG:3857 -r bilinear -dstalpha -of VRT "$WORK/orto3006.vrt" "$WORK/orto3857.vrt"

echo "4) gdal2tiles z7-16 ..."
gdal2tiles.py -z 7-16 -w none --xyz -r average --processes=6 "$WORK/orto3857.vrt" "$WORK/xyz" 2>"$WORK/g2t.log"
echo "   rutor: $(find "$WORK/xyz" -name '*.png' | wc -l)"

echo "5) Pack -> MBTiles -> PMTiles ..."
TILE_BOUNDS="13.60,55.70,15.17,56.58" TILE_NAME="ortofoto_blekinge" \
  python3 "$D/pack_mbtiles.py" "$WORK/xyz" "$WORK/orto.mbtiles" 7 16
mkdir -p "$DEST"
"$PMT" convert "$WORK/orto.mbtiles" "$OUT/ortofoto_blekinge.pmtiles"
cp "$OUT/ortofoto_blekinge.pmtiles" "$DEST/ortofoto_blekinge.pmtiles"

echo "DONE_ORTO_PMTILES"
ls -la "$DEST/ortofoto_blekinge.pmtiles"
"$PMT" show "$DEST/ortofoto_blekinge.pmtiles" 2>&1 | grep -iE 'min zoom|max zoom|tile type|bounds' || true
