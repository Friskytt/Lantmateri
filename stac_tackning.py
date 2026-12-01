# Flygfoto-täckning per kommun och flygår ur Lantmäteriets STAC (metadata är öppen).
# Täckning = andel av kommunens LANDYTA (SCB-polygon, ej hav) som täcks av bildrutornas utbredning.
#   python3 -I stac_tackning.py <KnKod,KnKod,...> <cache.json> > tackning.tsv
# IR (spektraltyp 'ir'/'cir' resp. _im##.tif) räknas inte – falskfärg.
import json, os, re, sys, urllib.request
from osgeo import ogr, osr

KODER = sys.argv[1].split(",")
CACHE = sys.argv[2]
SHP = "/mnt/c/Users/goran/source/repos/lantmateri/scb_kommun/Kommun_Sweref99TM.shp"
STAC = "https://api.lantmateriet.se/stac-bild/v1/search"

wgs = osr.SpatialReference(); wgs.ImportFromEPSG(4326); wgs.SetAxisMappingStrategy(osr.OAMS_TRADITIONAL_GIS_ORDER)
tm = osr.SpatialReference(); tm.ImportFromEPSG(3006); tm.SetAxisMappingStrategy(osr.OAMS_TRADITIONAL_GIS_ORDER)
till_tm = osr.CoordinateTransformation(wgs, tm)
till_wgs = osr.CoordinateTransformation(tm, wgs)

ds = ogr.Open(SHP); lyr = ds.GetLayer()
kommuner = {}
for f in lyr:
    if f.GetField("KnKod") in KODER:
        kommuner[f.GetField("KnKod")] = (f.GetField("KnNamn"), f.GetGeometryRef().Clone())
alla = None
for _, g in kommuner.values():
    alla = g.Clone() if alla is None else alla.Union(g)
e = alla.Clone(); e.Transform(till_wgs)
minx, maxx, miny, maxy = e.GetEnvelope()

if os.path.exists(CACHE):
    items = json.load(open(CACHE))
else:
    items, url = [], f"{STAC}?bbox={minx:.4f},{miny:.4f},{maxx:.4f},{maxy:.4f}&limit=1000"
    while url:
        with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "BygdeinventeringKartbygge/1.0"}), timeout=120) as r:
            d = json.load(r)
        for it in d.get("features", []):
            if not it.get("collection", "").startswith("orto"): continue
            href = it.get("assets", {}).get("data", {}).get("href", "")
            items.append({"c": it["collection"], "p": it["properties"], "g": it["geometry"], "h": href})
        url = next((l["href"] for l in d.get("links", []) if l.get("rel") == "next"), None)
        print(f"  hämtat {len(items)}", file=sys.stderr)
    json.dump(items, open(CACHE, "w"))

grupper = {}
for it in items:
    p = it["p"]; st = (p.get("spektraltyp") or "").lower()
    if "ir" in st or re.search(r"_im\d\d\.tif$", it["h"]): continue
    ar = p.get("flygar") or (p.get("datetime") or "????")[:4]
    nyckel = (it["c"], str(ar), st, p.get("upplosning"))
    g = ogr.CreateGeometryFromJson(json.dumps(it["g"])); g.Transform(till_tm)
    grupper.setdefault(nyckel, []).append(g)

print("knkod\tkommun\tkm2\tsamling\tflygar\tspektral\tupplosning\ttackning_pct\trutor")
for (c, ar, st, upl), geoms in sorted(grupper.items(), key=lambda kv: (kv[0][1], kv[0][0])):
    u = ogr.Geometry(ogr.wkbMultiPolygon)
    for g in geoms:
        if g.GetGeometryType() == ogr.wkbMultiPolygon:
            for i in range(g.GetGeometryCount()): u.AddGeometry(g.GetGeometryRef(i))
        else: u.AddGeometry(g)
    u = u.UnionCascaded()
    for kod, (namn, kg) in sorted(kommuner.items()):
        a = kg.GetArea()
        pct = 100 * u.Intersection(kg).GetArea() / a
        if pct >= 1:
            print(f"{kod}\t{namn}\t{a/1e6:.0f}\t{c}\t{ar}\t{st}\t{upl}\t{pct:.0f}\t{len(geoms)}")
