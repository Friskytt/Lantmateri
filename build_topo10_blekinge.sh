#!/bin/bash
# Kopierar Topografi 10 till ext4 (en gång) och bygger vektor-topo för Blekinges kommuner.
# Olofström är redan byggd 2026-08-11 (bbox) – lägg till "olofstrom|Olofströms kommun" nedan för att bygga om.
set -uo pipefail
SRC="/mnt/f/OneDrive/Desktop/Eget/Topografi 10"
DST="$HOME/topo10"
mkdir -p "$DST"
for f in mark hydro kommunikation byggnadsverk hojd text; do
  s="$SRC/${f}_sverige.gpkg"; d="$DST/${f}_sverige.gpkg"
  if [ ! -f "$d" ] || [ "$(stat -c%s "$s")" != "$(stat -c%s "$d")" ]; then
    echo "[$(date +%H:%M:%S)] kopierar ${f}_sverige.gpkg ($(du -h "$s" | cut -f1))"
    cp -f "$s" "$d.tmp" && mv -f "$d.tmp" "$d"
  fi
done
echo "[$(date +%H:%M:%S)] källor klara"

HERE="$(dirname "$0")"
for kk in "karlshamn|Karlshamns kommun" "solvesborg|Sölvesborgs kommun" "ronneby|Ronneby kommun" "karlskrona|Karlskrona kommun"; do
  id="${kk%%|*}"; namn="${kk#*|}"
  bash "$HERE/build_topo10_kommun.sh" "$id" "$namn" || echo "[$(date +%H:%M:%S)] $id: MISSLYCKADES"
done
echo "[$(date +%H:%M:%S)] ALLA KLARA"
