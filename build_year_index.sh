#!/bin/bash
# Arta​ls-index (bladens ytor + ar) i EPSG:4326 for ekonomiska + ortofoto.
# Appen visar aret for bladet under markoren.
set -e
IDX=/mnt/c/lantmateri_data/index
DEST=/mnt/c/WinWebb/www/mendys.se/tiles/hist
ORTO="/mnt/c/Privat/Projekt/Kartor/GIS/Historiska ortofoton"
mkdir -p "$DEST"

echo "1) Ekonomiska: Blekinge-blad -> geojson (location -> ar i appen) ..."
ogr2ogr -f GeoJSON -t_srs EPSG:4326 -spat 14.25 55.80 16.15 56.65 -spat_srs EPSG:4326 \
  -select location "$DEST/ekonomiska_years.geojson" "$IDX/ekorutor.shp" -overwrite 2>/dev/null
echo "   features: $(python3 -c "import json;print(len(json.load(open('$DEST/ekonomiska_years.geojson'))['features']))")"

echo "2) Ortofoto: per-bild footprint + ar ur filnamn ..."
python3 - "$ORTO" "$DEST/ortofoto_years.geojson" <<'PY'
import sys, glob, os, re, json
from osgeo import gdal, osr
srcdir, out = sys.argv[1], sys.argv[2]
s=osr.SpatialReference(); s.ImportFromEPSG(3006); s.SetAxisMappingStrategy(osr.OAMS_TRADITIONAL_GIS_ORDER)
d=osr.SpatialReference(); d.ImportFromEPSG(4326); d.SetAxisMappingStrategy(osr.OAMS_TRADITIONAL_GIS_ORDER)
ct=osr.CoordinateTransformation(s,d)
feats=[]
for tif in glob.glob(os.path.join(srcdir,'**','*.tif'), recursive=True):
    m=re.search(r'(18|19|20)\d{2}', os.path.basename(tif))
    year=int(m.group(0)) if m else None
    ds=gdal.Open(tif)
    if ds is None: continue
    gt=ds.GetGeoTransform(); w=ds.RasterXSize; h=ds.RasterYSize
    xs=[gt[0], gt[0]+w*gt[1]]; ys=[gt[3], gt[3]+h*gt[5]]
    minx,maxx=min(xs),max(xs); miny,maxy=min(ys),max(ys)
    ring=[]
    for x,y in [(minx,maxy),(maxx,maxy),(maxx,miny),(minx,miny),(minx,maxy)]:
        lon,lat,_=ct.TransformPoint(x,y); ring.append([round(lon,6),round(lat,6)])
    feats.append({"type":"Feature","properties":{"year":year,"file":os.path.basename(tif)},
                  "geometry":{"type":"Polygon","coordinates":[ring]}})
json.dump({"type":"FeatureCollection","features":feats}, open(out,'w'))
print("   features:", len(feats))
PY

cp "$DEST/ekonomiska_years.geojson" "$DEST/ortofoto_years.geojson" /mnt/c/lantmateri_data/ 2>/dev/null || true
echo "DONE_YEARS"
ls -la "$DEST"/ekonomiska_years.geojson "$DEST"/ortofoto_years.geojson
