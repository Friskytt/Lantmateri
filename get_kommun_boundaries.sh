#!/bin/bash
# Hämtar Blekinges kommun-polygoner (admin_level=7) via OSM Overpass -> GeoJSON per kommun.
# Används enbart som klippmask (ej omdistribution) -> ODbL ok.
set -e
IDX=/mnt/c/lantmateri_data/index
mkdir -p "$IDX/kommun_geo"
Q='[out:xml][timeout:180];
(
rel["admin_level"="7"]["name"="Olofströms kommun"];
rel["admin_level"="7"]["name"="Sölvesborgs kommun"];
rel["admin_level"="7"]["name"="Karlshamns kommun"];
rel["admin_level"="7"]["name"="Ronneby kommun"];
rel["admin_level"="7"]["name"="Karlskrona kommun"];
);
out body; >; out skel qt;'
echo "1) Overpass ..."
curl -s -X POST -d "$Q" https://overpass-api.de/api/interpreter -o "$IDX/blekinge.osm"
echo "   osm-storlek: $(wc -c < "$IDX/blekinge.osm") byte"
echo "2) OSM -> GeoJSON (multipolygons, admin_level=7) ..."
ogr2ogr -f GeoJSON "$IDX/blekinge_kommuner.geojson" "$IDX/blekinge.osm" multipolygons \
  -where "admin_level='7'" --config OSM_USE_CUSTOM_INDEXING NO 2>/dev/null
echo "3) Kommuner i filen:"
ogrinfo -ro -al "$IDX/blekinge_kommuner.geojson" 2>/dev/null | grep -iE "name \(String\)" | head
python3 - "$IDX" <<'PY'
import sys,json,os,unicodedata
idx=sys.argv[1]
d=json.load(open(os.path.join(idx,"blekinge_kommuner.geojson"),encoding="utf-8"))
def slug(s):
    s=s.replace("Olofströms","olofstrom").replace(" kommun","")
    m={"Olofström":"olofstrom","Sölvesborg":"solvesborg","Karlshamn":"karlshamn","Ronneby":"ronneby","Karlskrona":"karlskrona"}
    for k,v in m.items():
        if k in s: return v
    return "".join(c for c in unicodedata.normalize("NFKD",s.lower()) if c.isalnum())
n=0
for f in d["features"]:
    nm=f.get("properties",{}).get("name","")
    sl=slug(nm)
    fc={"type":"FeatureCollection","features":[{"type":"Feature","properties":{"name":nm},"geometry":f["geometry"]}]}
    json.dump(fc,open(os.path.join(idx,"kommun_geo",sl+".geojson"),"w"))
    n+=1
    print("  ",nm,"->",sl+".geojson")
print("klart:",n,"kommuner")
PY
