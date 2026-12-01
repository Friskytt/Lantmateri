#!/bin/bash
# Vektor-topo (Lantmäteriet Topografi 10) för EN kommun → <id>_topo.pmtiles + <id>_labels.pmtiles
# Samma recept som Olofström (2026-08-11): två tippecanoe-körningar + tile-join, etiketter separat.
# Klipps efter kommungränsen + 1 km buffert i stället för bbox.
# Gränsen tas från OpenStreetMap (admin_level 7, inkl. vattenområde). INTE SCB:s
# Kommun_Sweref99TM.shp – den är kraftigt förenklad (Karlskrona = 39 punkter) och
# skär bort öar som Trossö (Karlskrona centrum), Hasslö och Hanö.
#
#   build_topo10_kommun.sh <id> "<OSM-namn>" [gränsfil.osm]
#   t.ex.  build_topo10_kommun.sh karlshamn "Karlshamns kommun"
# Gränsfil: hämtad via Overpass från Windows-PowerShell (Overpass blockerar WSL/curl),
# se get_kommun_boundaries.sh. Standard = blekinge_kommuner.osm.
#
# Källa:  ~/topo10/*.gpkg   (kopia av "F:\OneDrive\Desktop\Eget\Topografi 10", se copy_topo10.sh)
# Arbete: ~/build_topo/<id>/ (ext4 – snabbt)
# Utdata: /mnt/f/SPARA/Kartprogram/tiles/<id>_topo.pmtiles, <id>_labels.pmtiles
set -euo pipefail
export OSM_USE_CUSTOM_INDEXING=NO   # Overpass "out skel qt" ger osorterade nod-id

K="$1"; OSMNAMN="$2"
SRC="$HOME/topo10"
GRANS="${3:-/mnt/c/Users/goran/source/repos/lantmateri/blekinge_kommuner.osm}"
B="$HOME/build_topo/$K"
OUT="/mnt/f/SPARA/Kartprogram/tiles"
mkdir -p "$B" "$OUT"
log(){ echo "[$(date +%H:%M:%S)] $K: $*"; }

# 1. Klipp-polygon: kommunen + 1 km (SWEREF99 TM, samma som källan)
rm -f "$B/clip.gpkg"
ogr2ogr -f GPKG "$B/clip.gpkg" "$GRANS" -nln clip -a_srs EPSG:3006 -nlt MULTIPOLYGON -dialect sqlite \
  -sql "SELECT ST_Buffer(ST_Transform(geometry,3006),1000) AS geometry FROM multipolygons WHERE admin_level='7' AND name='$OSMNAMN'"
[ "$(ogrinfo -ro -q "$B/clip.gpkg" -sql 'SELECT COUNT(*) n FROM clip' | grep -o '= [0-9]*' | tr -d '= ')" = "1" ] \
  || { echo "Hittade ingen gräns för '$OSMNAMN' i $GRANS"; exit 1; }
# Kustkommuner: OSM-gränsen går ut till territorialgränsen – ta bort havet som ligger mer än HAVKLIPP meter
# från land/öar (2026-12-01). HAVKLIPP=0 stänger av. Inlandskommuner påverkas inte.
if [ "${HAVKLIPP:-1000}" != "0" ]; then
  log "havklipp ${HAVKLIPP:-1000} m"
  (ulimit -v 12000000; python3 -I "$(dirname "$(realpath "$0")")/hav_klipp.py" "$B/clip.gpkg" "$SRC/mark_sverige.gpkg" "${HAVKLIPP:-1000}") || { log "havklipp misslyckades"; exit 1; }
fi
read XMIN XMAX YMIN YMAX < <(ogrinfo -ro -so "$B/clip.gpkg" clip | sed -n 's/^Extent: (\([0-9.]*\), \([0-9.]*\)) - (\([0-9.]*\), \([0-9.]*\))/\1 \3 \2 \4/p')
log "klipp-bbox $XMIN $YMIN $XMAX $YMAX"

clip(){ # namn gpkg lager
  log "klipper $1"
  rm -f "$B/$1.geojsons"
  ogr2ogr -f GeoJSONSeq "$B/$1.geojsons" "$SRC/$2_sverige.gpkg" "$3" \
    -spat "$XMIN" "$YMIN" "$XMAX" "$YMAX" -clipsrc "$B/clip.gpkg" \
    -t_srs EPSG:4326 -lco COORDINATE_PRECISION=7
}
clip mark          mark          mark
clip markkantlinje mark          markkantlinje
clip hydrolinje    hydro         hydrolinje
clip hydropunkt    hydro         hydropunkt
clip vag           kommunikation vaglinje
clip ovrigvag      kommunikation ovrig_vag
clip rals          kommunikation ralstrafik
clip byggnad       byggnadsverk  byggnad
clip hojd          hojd          hojdlinje
clip text          text          textobjekt

# 2. Etiketter: en BEBTÄTTX per tätortsnamn (källan har ibland flera → dubbla namn med allow-overlap)
log "dedup etiketter"
python3 - "$B/text.geojsons" "$B/text_dedup.geojsons" <<'PY'
import json, sys
seen, n_in, n_out = set(), 0, 0
with open(sys.argv[1], encoding="utf-8") as f, open(sys.argv[2], "w", encoding="utf-8") as o:
    for line in f:
        line = line.strip().lstrip("\x1e")
        if not line: continue
        n_in += 1
        p = json.loads(line)["properties"]
        if p.get("detaljtyp") == "BEBTÄTTX" and (p.get("tdelidx") or 0) <= 1:
            key = p.get("regtext")
            if key in seen: continue
            seen.add(key)
        o.write(line + "\n"); n_out += 1
print(f"  text {n_in} -> {n_out}")
PY

# 3. Tiles (exakt Olofström-receptet)
log "tippecanoe höjdkurvor (z12-14)"
tippecanoe -o "$B/topo_hojd.pmtiles" -Z12 -z14 --drop-densest-as-needed --maximum-tile-bytes=3000000 \
  --force -q -t "$B" -L hojd:"$B/hojd.geojsons"
log "tippecanoe bas (z6-14)"
tippecanoe -o "$B/topo_base.pmtiles" -Z6 -z14 --drop-densest-as-needed --extend-zooms-if-still-dropping \
  --maximum-tile-bytes=3000000 --force -q -t "$B" \
  -L mark:"$B/mark.geojsons" -L markkantlinje:"$B/markkantlinje.geojsons" \
  -L hydrolinje:"$B/hydrolinje.geojsons" -L hydropunkt:"$B/hydropunkt.geojsons" \
  -L vag:"$B/vag.geojsons" -L ovrigvag:"$B/ovrigvag.geojsons" -L rals:"$B/rals.geojsons" \
  -L byggnad:"$B/byggnad.geojsons"
log "tile-join"
tile-join -o "$B/${K}_topo.pmtiles" --no-tile-size-limit --force "$B/topo_base.pmtiles" "$B/topo_hojd.pmtiles"
log "etiketter"
tippecanoe -o "$B/${K}_labels.pmtiles" -Z6 -z14 -B6 -r1 -l text --force -q -t "$B" "$B/text_dedup.geojsons"

cp -f "$B/${K}_topo.pmtiles" "$B/${K}_labels.pmtiles" "$OUT/"
log "KLAR: $(du -h "$B/${K}_topo.pmtiles" | cut -f1) topo, $(du -h "$B/${K}_labels.pmtiles" | cut -f1) etiketter"
