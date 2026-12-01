#!/bin/bash
# De ovriga 4 Blekinge-kommunerna (Olofstrom redan byggd & verifierad).
set -e
D=$(dirname "$0")
sed -i 's/\r$//' "$D/build_kommun.sh" "$D/pack_mbtiles.py"
chmod +x "$D/build_kommun.sh"

#            namn         minlon minlat maxlon maxlat minz maxz
"$D/build_kommun.sh" solvesborg  14.40 55.95 14.80 56.20 7 16
"$D/build_kommun.sh" karlshamn   14.55 56.00 15.15 56.45 7 16
"$D/build_kommun.sh" ronneby     14.90 56.05 15.55 56.55 7 16
"$D/build_kommun.sh" karlskrona  15.30 55.90 16.10 56.45 7 16

echo "ALLA_KLARA"
ls -la /mnt/c/lantmateri_data/kommun/
