#!/bin/bash
# Flygfoto för Skånekommunerna som gränsar till Blekinge – samma regler som Blekinge (alla flygår med minst 50 % täckning).
# Minst först, så något blir klart tidigt. Kommungränsen tas från topobygget (~/build_topo/<id>/clip.gpkg).
#   bash build_orto_skane_grans.sh [plan|build]   -> logg /mnt/f/SPARA/Kartprogram/orto_skane_grans.log
cd "$(dirname "$0")"
LAGE="${1:-build}"
while IFS='|' read -r ID OSM KN; do
  python3 -I build_orto_kommun.py "$LAGE" "$ID" "$OSM" "$KN" --min 50
done <<'EOF'
bromolla|Bromölla kommun|1272
osby|Osby kommun|1273
kristianstad|Kristianstads kommun|1290
EOF
