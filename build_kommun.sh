#!/bin/bash
# Bygger PMTiles for EN kommun fran den LOKALA Sverige-gpkg:n.
# Lokal extraktion = snabb och palitlig (inga /vsicurl-timeouts, inga tomma rutor).
#
# Anvandning:  ./build_kommun.sh <namn> <minlon> <minlat> <maxlon> <maxlat> [minz] [maxz]
# Ex:          ./build_kommun.sh karlshamn 14.55 56.05 15.10 56.45 7 16
set -e

NAME=$1
MINLON=$2; MINLAT=$3; MAXLON=$4; MAXLAT=$5
MINZ=${6:-7}
MAXZ=${7:-16}

SRC=/mnt/c/lantmateri_data/sverige_topo.gpkg
OUTDIR=/mnt/c/lantmateri_data/kommun
WORK=$HOME/kommun_$NAME
DEST=/mnt/c/WinWebb/www/mendys.se/tiles/kommun
PMT=$HOME/pmtiles

mkdir -p "$OUTDIR" "$DEST"
rm -rf "$WORK"; mkdir -p "$WORK"

echo "=== $NAME  ($MINLON,$MINLAT .. $MAXLON,$MAXLAT)  z$MINZ-$MAXZ ==="

echo "1) Klipper ut ur lokal gpkg (z16-pyramidniva) ..."
gdal_translate -oo ZOOM_LEVEL=16 \
  -projwin $MINLON $MAXLAT $MAXLON $MINLAT -projwin_srs EPSG:4326 \
  "$SRC" "$WORK/$NAME.tif"
echo "   -> $(ls -la "$WORK/$NAME.tif" | awk '{print $5}') bytes"

echo "2) gdal2tiles XYZ z$MINZ-$MAXZ ..."
gdal2tiles.py -z $MINZ-$MAXZ -w none --xyz -r average --processes=6 \
  "$WORK/$NAME.tif" "$WORK/xyz" 2>"$WORK/g2t.log"
echo "   XYZ-rutor: $(find "$WORK/xyz" -name '*.png' | wc -l)"

echo "3) Packar XYZ -> MBTiles ..."
D=$(dirname "$0")
TILE_BOUNDS="$MINLON,$MINLAT,$MAXLON,$MAXLAT" TILE_NAME="$NAME" \
  python3 "$D/pack_mbtiles.py" "$WORK/xyz" "$WORK/$NAME.mbtiles" $MINZ $MAXZ

echo "4) MBTiles -> PMTiles ..."
if [ ! -x "$PMT" ]; then
  curl -sL -o "$HOME/pm.tar.gz" https://github.com/protomaps/go-pmtiles/releases/download/v1.31.2/go-pmtiles_1.31.2_Linux_x86_64.tar.gz
  tar -xzf "$HOME/pm.tar.gz" -C "$HOME" pmtiles
fi
"$PMT" convert "$WORK/$NAME.mbtiles" "$OUTDIR/$NAME.pmtiles"
cp "$OUTDIR/$NAME.pmtiles" "$DEST/$NAME.pmtiles"

echo "DONE $NAME"
ls -la "$OUTDIR/$NAME.pmtiles"
"$PMT" show "$OUTDIR/$NAME.pmtiles" 2>&1 | grep -iE 'min zoom|max zoom|tile type|bounds' || true
