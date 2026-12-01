#!/bin/bash
# Osby: luckår (2026-11-16) – norra remsan (fotoblocket som flygs udda år) fylls med närmaste år som EGET år.
# Väntar tills huvudbygget build_orto_skane_grans.sh är klart, bygger sedan bara de år som saknas (befintliga hoppas över).
#   setsid nohup bash build_orto_osby_fyll.sh >> "/mnt/f/SPARA/Kartprogram/orto_skane_grans.log" 2>&1 &
cd "$(dirname "$0")"
while pgrep -f build_orto_skane_grans.sh > /dev/null; do sleep 300; done
echo "[$(date +%H:%M:%S)] === osby luckår startar"
python3 -I build_orto_kommun.py build osby "Osby kommun" 1273 --min 50 --fyll
