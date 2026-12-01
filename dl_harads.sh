#!/bin/bash
# Ladda ner Blekinges häradsekonomiska blad (serien J112-4-*)
set -u
mkdir -p /root/harads_ble
cd /root/harads_ble
base="ftp://download-opendata.lantmateriet.se/Haradsekonomiska_kartan/H%C3%A4radsekonomiska_Kartan_S%C3%B6dra"
got=0
for n in $(seq 1 49) 28a 49a; do
  if curl -s -f -o "112_4-${n}.tif" "$base/J112-4-${n}/112_4-${n}_0.tif"; then
    echo "got $n"
    got=$((got+1))
  else
    rm -f "112_4-${n}.tif"
  fi
done
echo "DONE_HARADS antal=$got"
du -sh /root/harads_ble
