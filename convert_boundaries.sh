#!/bin/bash
# OSM (kommun-relationer) -> GeoJSON per kommun (klippmask).
set -e
L=/mnt/c/Users/goran/source/repos/lantmateri
IDX=/mnt/c/lantmateri_data/index
mkdir -p "$IDX/kommun_geo"
echo "1) OSM -> GeoJSON (multipolygons, admin_level=7) ..."
ogr2ogr -f GeoJSON "$IDX/blekinge_kommuner.geojson" "$L/blekinge_kommuner.osm" multipolygons \
  -where "admin_level='7'" --config OSM_USE_CUSTOM_INDEXING NO 2>/dev/null
echo "2) Kommuner + split ..."
python3 - "$IDX" <<'PY'
import sys,json,os
idx=sys.argv[1]
d=json.load(open(os.path.join(idx,"blekinge_kommuner.geojson"),encoding="utf-8"))
m={"Olofström":"olofstrom","Sölvesborg":"solvesborg","Karlshamn":"karlshamn","Ronneby":"ronneby","Karlskrona":"karlskrona"}
def slug(nm):
    for k,v in m.items():
        if k in (nm or ""): return v
    return None
n=0
for f in d["features"]:
    nm=f.get("properties",{}).get("name","")
    sl=slug(nm)
    if not sl: continue
    fc={"type":"FeatureCollection","features":[{"type":"Feature","properties":{"name":nm},"geometry":f["geometry"]}]}
    json.dump(fc,open(os.path.join(idx,"kommun_geo",sl+".geojson"),"w"))
    # bbox for kontroll
    import itertools
    def coords(g):
        t=g["type"];c=g["coordinates"]
        if t=="Polygon": return [p for ring in c for p in ring]
        if t=="MultiPolygon": return [p for poly in c for ring in poly for p in ring]
        return []
    cs=coords(f["geometry"]); xs=[p[0] for p in cs]; ys=[p[1] for p in cs]
    print("  ",nm,"->",sl,"bbox=%.3f,%.3f,%.3f,%.3f"%(min(xs),min(ys),max(xs),max(ys)),"pts=",len(cs))
    n+=1
print("klart:",n,"kommuner")
PY
ls -la "$IDX/kommun_geo"/*.geojson
