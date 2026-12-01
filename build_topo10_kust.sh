#!/bin/bash
# Havklipp för hela Sveriges kust: för varje kommun i kustlänen provas klippningen först (snabbt); bara
# kommuner där öppet hav faktiskt tas bort byggs om och publiceras (build_topo10_havklipp.sh).
# Redan klara (topo.url slutar på _h1) hoppas över, så skriptet kan startas om.
#   build_topo10_kust.sh   (logg: /mnt/f/SPARA/Kartprogram/topo_kust.log)
set -uo pipefail
cd "$(dirname "$0")"
export OSM_USE_CUSTOM_INDEXING=NO
WEB="/mnt/c/WinWebb/www/skaneland.nu/tiles/kommun"
SRC="$HOME/topo10/mark_sverige.gpkg"
T="$HOME/build_kustcheck"; mkdir -p "$T"
# lista|gränsfil – söder → norr längs kusten
PAR=("syd_kommuner.txt|syd_kommuner.osm" "grans/lan_N.txt|grans/lan_N_sort.osm" "grans/lan_O.txt|grans/lan_O_sort.osm"
     "grans/lan_E.txt|grans/lan_E_sort.osm" "grans/lan_I.txt|grans/lan_I_sort.osm" "grans/lan_D.txt|grans/lan_D_sort.osm"
     "grans/lan_AB.txt|grans/lan_AB_sort.osm" "grans/lan_C.txt|grans/lan_C_sort.osm" "grans/lan_X.txt|grans/lan_X_sort.osm"
     "grans/lan_Y.txt|grans/lan_Y_sort.osm" "grans/lan_AC.txt|grans/lan_AC_sort.osm" "grans/lan_BD.txt|grans/lan_BD_sort.osm")
byggda=0; inland=0; klara=0; fel=()
for par in "${PAR[@]}"; do
  LISTA="${par%%|*}"; GRANS="${par#*|}"
  echo "=== $LISTA $(date +%H:%M:%S)"
  while IFS='|' read -r K OSMNAMN NAMN; do
    [ -z "$K" ] && continue
    if grep -q '_h1\.pmtiles' "$WEB/$K.json" 2>/dev/null; then klara=$((klara+1)); continue; fi
    rm -f "$T/$K.gpkg"
    ogr2ogr -f GPKG "$T/$K.gpkg" "$GRANS" -nln clip -a_srs EPSG:3006 -nlt MULTIPOLYGON -dialect sqlite \
      -sql "SELECT ST_Buffer(ST_Transform(geometry,3006),1000) AS geometry FROM multipolygons WHERE admin_level='7' AND name='$OSMNAMN'" 2>/dev/null
    # Minnestak 12 GB: en kommun som spräcker det ska ge ett fel, inte få OOM-killern att fälla hela WSL.
    res=$( (ulimit -v 12000000; python3 -I hav_klipp.py "$T/$K.gpkg" "$SRC" 1000) 2>&1 | grep -v -i -E 'warning|memory leak')
    rm -f "$T/$K.gpkg"
    if grep -q -E 'Traceback|MemoryError|bad_alloc' <<<"$res"; then echo "!!! $K havklipp-test MISSLYCKADES"; tail -3 <<<"$res"; fel+=("$K"); continue; fi
    if ! grep -q 'klipp-ytan' <<<"$res"; then inland=$((inland+1)); continue; fi
    # Klippningen tar nästan inget (t.ex. Lidingö, Nacka: hav bara i smala sund) → ingen ombyggnad.
    if grep -qE '\(−-?0 %\)' <<<"$res"; then inland=$((inland+1)); continue; fi
    echo "[$(date +%H:%M:%S)] $K:$res"
    out=$(bash build_topo10_havklipp.sh "$GRANS" "$K|$OSMNAMN" < /dev/null 2>&1)
    if grep -q '^\[publicerad\]' <<<"$out"; then grep '^\[publicerad\]' <<<"$out"; byggda=$((byggda+1))
    else echo "!!! $K MISSLYCKADES"; tail -5 <<<"$out"; fel+=("$K"); fi
  done < "$LISTA"
done
echo "=== KUSTEN KLAR $(date +%H:%M:%S): $byggda ombyggda, $inland utan öppet hav, $klara redan klara, ${#fel[@]} fel ${fel[*]:-}"
