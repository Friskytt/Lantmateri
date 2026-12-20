#!/bin/bash
# Bygger terrängskuggning (mjuk + skarp) och flygfoton för EN kommun – samma kedja som build_tingsryd.sh:
# alla flygår med minst 50 % täckning + luckår (--fyll). Varje del publiceras direkt (E:\tiles + <id>.json).
#   bash bygg_kommun.sh <id>                          (OSM-namn och KnKod slås upp med kommun_slaa.py)
#   bash bygg_kommun.sh <id> "<OSM-namn>" <KnKod>
# Används av byggkön (byggko.ps1) men går att köra för hand. Omstart = samma kommando: det som redan är
# publicerat hoppas över. Raderna "=== STEG: …" visas som steg i Kontrollpanel-appen.
set -o pipefail
cd "$(dirname "$0")"
ID="$1"; OSM="$2"; KN="$3"
if [ -n "$ID" ] && [ -z "$OSM" ]; then
    RAD=$(python3 -I kommun_slaa.py "$ID" 2>&1) ||{ echo "!!! $RAD"; exit 2; }
    IFS='|' read -r ID OSM KN NAMN <<< "$RAD"
fi
if [ -z "$ID" ] || [ -z "$OSM" ] || [ -z "$KN" ]; then echo "Användning: bygg_kommun.sh <id> [\"<OSM-namn>\" <KnKod>]"; exit 2; fi
echo "[$(date +%H:%M:%S)] $ID – $OSM ($KN)"
steg() { echo "[$(date +%H:%M:%S)] === STEG: $1"; }
FEL=0
# Ett annat skuggningsbygge för samma kommun (t.ex. startat för hand) – vänta, de tål inte att dela minnet.
while pgrep -f "build_(laser)?skuggning_kommun\.py build $ID " > /dev/null; do sleep 120; done

steg "Mjuk terrängskuggning"
python3 -I build_skuggning_kommun.py build "$ID" "$OSM" || { echo "!!! mjuk terrängskuggning misslyckades"; FEL=1; }

steg "Skarp terrängskuggning (laser)"
~/laser_venv/bin/python -I build_laserskuggning_kommun.py build "$ID" "$OSM" || { echo "!!! skarp terrängskuggning misslyckades"; FEL=1; }

steg "Flygfoton (minst 50 % + luckår)"
python3 -I build_orto_kommun.py build "$ID" "$OSM" "$KN" --min 50 --fyll 2>&1 | tee /tmp/bygg_orto_$ID.log || FEL=1
grep -q "MISSLYCKADES" /tmp/bygg_orto_$ID.log && FEL=1

if [ $FEL -eq 0 ]; then steg "Klart"; else steg "Klart med fel"; fi
exit $FEL
