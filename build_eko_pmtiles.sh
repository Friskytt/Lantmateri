#!/bin/bash
# Ekonomiska kartan Blekinge -> ett georefererat overlager (PMTiles).
# Bladen ar RT90/EPSG:3021 med .tfw (5000px = 5km, ligger pa rutnat -> passar ihop).
set -e
DATA=/mnt/c/lantmateri_data/eko
WORK=$HOME/eko_build
DEST=/mnt/c/WinWebb/www/mendys.se/tiles/hist
OUT=/mnt/c/lantmateri_data
PMT=$HOME/pmtiles
D=$(dirname "$0")
rm -rf "$WORK"; mkdir -p "$WORK/vrt"

echo "1) Per-blad VRT med SRS EPSG:3021 ..."
n=0
find "$DATA" -iname '*.tif' | while read -r tif; do
  b=$(basename "$tif" .tif)
  gdal_translate -q -of VRT -a_srs EPSG:3021 "$tif" "$WORK/vrt/$b.vrt"
  n=$((n+1)); if [ $((n%100)) -eq 0 ]; then echo "   $n"; fi
done
ls "$WORK"/vrt/*.vrt > "$WORK/list.txt"
echo "   VRT: $(wc -l < "$WORK/list.txt")"

echo "2) Mosaik-VRT ..."
gdalbuildvrt -q -input_file_list "$WORK/list.txt" "$WORK/eko3021.vrt"

echo "3) Warp -> EPSG:3857 (VRT) ..."
gdalwarp -q -t_srs EPSG:3857 -r bilinear -of VRT "$WORK/eko3021.vrt" "$WORK/eko3857.vrt"

echo "4) gdal2tiles z7-16 ..."
gdal2tiles.py -z 7-16 -w none --xyz -r average --processes=6 "$WORK/eko3857.vrt" "$WORK/xyz" 2>"$WORK/g2t.log"
echo "   rutor: $(find "$WORK/xyz" -name '*.png' | wc -l)"

echo "5) Pack -> MBTiles -> PMTiles ..."
TILE_BOUNDS="14.25,55.80,16.15,56.65" TILE_NAME="ekonomiska_blekinge" \
  python3 "$D/pack_mbtiles.py" "$WORK/xyz" "$WORK/eko.mbtiles" 7 16
if [ ! -x "$PMT" ]; then
  curl -sL -o "$HOME/pm.tar.gz" https://github.com/protomaps/go-pmtiles/releases/download/v1.31.2/go-pmtiles_1.31.2_Linux_x86_64.tar.gz
  tar -xzf "$HOME/pm.tar.gz" -C "$HOME" pmtiles
fi
mkdir -p "$DEST"
"$PMT" convert "$WORK/eko.mbtiles" "$OUT/ekonomiska_blekinge.pmtiles"
cp "$OUT/ekonomiska_blekinge.pmtiles" "$DEST/ekonomiska_blekinge.pmtiles"

echo "DONE_EKO_PMTILES"
ls -la "$DEST/ekonomiska_blekinge.pmtiles"
"$PMT" show "$DEST/ekonomiska_blekinge.pmtiles" 2>&1 | grep -iE 'min zoom|max zoom|tile type|bounds' || true
