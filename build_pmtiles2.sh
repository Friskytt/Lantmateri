#!/bin/bash
# XYZ -> MBTiles -> PMTiles (pålitlig väg). Arg: minzoom maxzoom
set -e
MINZ=${1:-7}
MAXZ=${2:-13}
cd /root
echo "1) gdal2tiles XYZ z$MINZ-$MAXZ (lokalt från blekinge.tif) ..."
rm -rf /root/xyz
gdal2tiles.py -z $MINZ-$MAXZ -w none --xyz -r average --processes=6 blekinge.tif /root/xyz 2>/root/g2t.log
echo "   XYZ-rutor: $(find /root/xyz -name '*.png' | wc -l)"
echo "2) Packar XYZ -> MBTiles ..."
D=$(dirname "$0")
python3 "$D/pack_mbtiles.py" /root/xyz /root/blekinge.mbtiles $MINZ $MAXZ
echo "3) Hämtar pmtiles-CLI om saknas ..."
if [ ! -x /root/pmtiles ]; then
  curl -sL -o /root/pm.tar.gz https://github.com/protomaps/go-pmtiles/releases/download/v1.31.2/go-pmtiles_1.31.2_Linux_x86_64.tar.gz
  tar -xzf /root/pm.tar.gz -C /root pmtiles
fi
echo "4) MBTiles -> PMTiles ..."
/root/pmtiles convert /root/blekinge.mbtiles /mnt/c/WinWebb/www/mendys.se/tiles/blekinge_topo.pmtiles
echo "DONE_PMTILES"
ls -la /mnt/c/WinWebb/www/mendys.se/tiles/blekinge_topo.pmtiles
/root/pmtiles show /mnt/c/WinWebb/www/mendys.se/tiles/blekinge_topo.pmtiles 2>&1 | grep -iE 'min zoom|max zoom|tile type|bounds'
