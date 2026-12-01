#!/bin/bash
# Hamtar Blekinge-bladen for Haradsekonomiska + Generalstabskartan (Sodra).
# Bladlistor skapas av select_blekinge.sh. Korr automatiskt efter baskartan.
set -e
BASE=ftp://download-opendata.lantmateriet.se
HAR="$BASE/Haradsekonomiska_kartan/H%C3%A4radsekonomiska_Kartan_S%C3%B6dra"
GEN="$BASE/Generalstabskartan/Generalstabskartan_S%C3%B6dra"
IDX=/mnt/c/lantmateri_data/index
DATA=/mnt/c/lantmateri_data

get_series () {   # $1=listfil  $2=baseurl  $3=destmapp
  local list=$1 url=$2 dest=$3
  mkdir -p "$dest"
  local n=0 tot=$(wc -l < "$list")
  while read -r blad; do
    [ -z "$blad" ] && continue
    n=$((n+1))
    echo "[$n/$tot] $blad"
    wget -q -c -r -l1 -np -nd -R 'index.html*' \
         -P "$dest/$blad" "$url/$blad/" || echo "   VARNING: $blad misslyckades"
  done < "$list"
}

echo "=== Haradsekonomiska (73 blad) ==="
get_series "$IDX/harads_blekinge.txt"  "$HAR" "$DATA/harads"
echo "=== Generalstabskartan (8 blad) ==="
get_series "$IDX/general_blekinge.txt" "$GEN" "$DATA/general"

echo "DONE_HIST"
du -sh "$DATA/harads" "$DATA/general"
find "$DATA/harads" "$DATA/general" -iname '*.tif' | wc -l
