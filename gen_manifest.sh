#!/bin/bash
# Genererar katalog-manifest (Län/Kommun -> kartor med URL + exakt storlek) för appen.
set -e
DEST=/mnt/c/WinWebb/www/mendys.se/tiles
python3 - "$DEST" <<'PY'
import sys, os, json
tiles=sys.argv[1]
BASE="https://mendys.se/tiles"
def sz(p):
    return os.path.getsize(p) if os.path.exists(p) else 0
# kommun: (id, namn, centerLon, centerLat, bbox[minlon,minlat,maxlon,maxlat])
kommuner=[
 ("olofstrom","Olofström",14.53,56.278,[14.3901,56.1905,14.7468,56.46]),   # OSM-kommungränsen (2026-12-01)
 # Kustkommunerna: landytan inkl. öar inom OSM-gränsen (Topografi 10 mark utan hav/sjö), 2026-12-01
 ("solvesborg","Sölvesborg",14.575,56.05,[14.5346,55.9902,14.8705,56.2076]),
 ("karlshamn","Karlshamn",14.86,56.17,[14.6486,56.1102,15.0716,56.3899]),
 ("ronneby","Ronneby",15.28,56.21,[14.9308,56.1105,15.5112,56.5006]),
 ("karlskrona","Karlskrona",15.59,56.16,[15.3009,55.9463,16.0750,56.5035]),
]
def mp(mid,name,typ,fname,years=None):
    p=os.path.join(tiles,"kommun",fname)
    b=sz(p)
    if b<2_000_000:  # <2MB = saknas/ingen täckning
        return None
    m={"id":"kommun/"+fname[:-8],"name":name,"type":typ,"url":BASE+"/kommun/"+fname,"bytes":b}
    if years: m["yearsUrl"]=BASE+"/hist/"+years
    return m
out={"version":1,"lan":[{"id":"K","name":"Blekinge","kommuner":[]}]}
for kid,kn,clon,clat,bbox in kommuner:
    maps=[]
    for spec in [
        (kid+".pmtiles","Topografisk (Lantmäteriet)","base",None),
        (kid+"_ekonomiska.pmtiles","Ekonomiska kartan","overlay","ekonomiska_years.geojson"),
        (kid+"_ortofoto.pmtiles","Historiskt ortofoto","overlay","ortofoto_years.geojson"),
    ]:
        m=mp(None,spec[1],spec[2],spec[0],spec[3])
        if m: maps.append(m)
    out["lan"][0]["kommuner"].append({"id":kid,"name":kn,"center":[clon,clat],"bbox":bbox,"maps":maps})
json.dump(out, open(os.path.join(tiles,"manifest.json"),"w"), ensure_ascii=False, indent=1)
print("manifest.json skriven")
for k in out["lan"][0]["kommuner"]:
    print(" ",k["name"],"-",", ".join(m["name"]+" "+str(round(m["bytes"]/1048576))+"MB" for m in k["maps"]))
PY
echo "--- HTTPS-test ---"
curl -s -o /dev/null -w "manifest.json: HTTP %{http_code}\n" https://mendys.se/tiles/manifest.json
