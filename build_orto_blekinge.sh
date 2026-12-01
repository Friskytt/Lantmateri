#!/bin/bash
# Flygfoto för Blekinge – alla flygår med minst 50 % täckning, minst först så något blir klart tidigt.
# Olofströms befintliga år (tiles/test) behålls; bara saknade år byggs.
#   bash build_orto_blekinge.sh [plan|build]   -> logg /mnt/f/SPARA/Kartprogram/orto_blekinge.log
cd "$(dirname "$0")"
LAGE="${1:-build}"
while IFS='|' read -r ID OSM KN; do
  python3 -I build_orto_kommun.py "$LAGE" "$ID" "$OSM" "$KN" --min 50
done <<'EOF'
solvesborg|Sölvesborgs kommun|1083
karlshamn|Karlshamns kommun|1082
olofstrom|Olofströms kommun|1060
ronneby|Ronneby kommun|1081
karlskrona|Karlskrona kommun|1080
EOF
