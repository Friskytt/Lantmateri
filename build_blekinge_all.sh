#!/bin/bash
# Bygger alla 5 Blekinge-kommuner (bbox med liten marginal, overlapp ar ok).
set -e
D=$(dirname "$0")
sed -i 's/\r$//' "$D/build_kommun.sh" "$D/pack_mbtiles.py" 2>/dev/null || true
chmod +x "$D/build_kommun.sh"

#            namn         minlon minlat maxlon maxlat
"$D/build_kommun.sh" olofstrom   14.30 56.15 14.85 56.55
"$D/build_kommun.sh" solvesborg  14.40 55.95 14.80 56.20
"$D/build_kommun.sh" karlshamn   14.55 56.00 15.15 56.45
"$D/build_kommun.sh" ronneby     14.90 56.05 15.55 56.55
"$D/build_kommun.sh" karlskrona  15.30 55.90 16.10 56.45

echo "ALLA KLARA"
ls -la /mnt/c/lantmateri_data/kommun/
