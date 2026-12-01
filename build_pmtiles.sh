#!/bin/bash
# Bygg PMTiles (raster) från Blekinge-z16-rastret
set -e
cd /root

echo "1) MBTiles från blekinge.tif ..."
rm -f blekinge.mbtiles
gdal_translate blekinge.tif blekinge.mbtiles -of MBTILES -co TILE_FORMAT=PNG -co RESAMPLING=AVERAGE

echo "2) Bygger översiktsnivåer (lägre zoom) ..."
gdaladdo -r average blekinge.mbtiles 2 4 8 16 32 64 128 256 512 1024

echo "3) Hämtar pmtiles-CLI (linux) om den saknas ..."
if [ ! -x /root/pmtiles ]; then
  curl -sL -o /root/pm.tar.gz https://github.com/protomaps/go-pmtiles/releases/download/v1.31.2/go-pmtiles_1.31.2_Linux_x86_64.tar.gz
  tar -xzf /root/pm.tar.gz -C /root pmtiles
fi

echo "4) Konverterar MBTiles -> PMTiles ..."
/root/pmtiles convert blekinge.mbtiles /mnt/c/WinWebb/www/mendys.se/tiles/blekinge_topo.pmtiles

echo "DONE_PMTILES"
ls -la /mnt/c/WinWebb/www/mendys.se/tiles/blekinge_topo.pmtiles
/root/pmtiles show /mnt/c/WinWebb/www/mendys.se/tiles/blekinge_topo.pmtiles 2>&1 | grep -iE 'min zoom|max zoom|tile type|bounds'
