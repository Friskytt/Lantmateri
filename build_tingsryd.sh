#!/bin/bash
# Tingsryds kommun (2026-11-21): terrängskuggning (mjuk + skarp) och flygfoto med Skåne-regeln:
# alla flygår med minst 50 % täckning + luckår (--fyll: närmaste år som täcker luckan, som eget delår).
# Topo finns sedan 2026-10-28. Körs i följd (inte parallellt) – punktmolnet och gdal2tiles tål inte att dela minnet.
# Omstart = samma kommando: det som redan är publicerat hoppas över. Väntar först om ett laserbygge redan pågår.
#   setsid nohup bash build_tingsryd.sh >> /mnt/f/SPARA/Kartprogram/tingsryd.log 2>&1 &
cd "$(dirname "$0")"
ID=tingsryd; OSM="Tingsryds kommun"; KN=0763
while pgrep -f "build_(laser)?skuggning_kommun\.py build $ID" > /dev/null; do sleep 120; done
echo "[$(date +%H:%M:%S)] === mjuk terrängskuggning"
python3 -I build_skuggning_kommun.py build $ID "$OSM"
echo "[$(date +%H:%M:%S)] === skarp terrängskuggning (laser)"
~/laser_venv/bin/python -I build_laserskuggning_kommun.py build $ID "$OSM"
echo "[$(date +%H:%M:%S)] === flygfoto (minst 50 % + luckår)"
python3 -I build_orto_kommun.py build $ID "$OSM" $KN --min 50 --fyll
# 1957 (2 %) är gammalt och tas med ändå (användarens beslut) – 2010 (2 %) och 2004 (7 %) hoppas över.
python3 -I build_orto_kommun.py build $ID "$OSM" $KN --min 0.5 --ar 1957
echo "[$(date +%H:%M:%S)] === TINGSRYD KLART"
