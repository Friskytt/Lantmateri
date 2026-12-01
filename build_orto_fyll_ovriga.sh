#!/bin/bash
# Bromölla och Kristianstad: luckår (2026-11-16) – samma regel som Osby (--fyll: närmaste år som täcker luckan, som eget år).
# Väntar tills huvudbygget och Osbys luckår är klara, bygger sedan bara de år som saknas (befintliga hoppas över).
#   setsid nohup bash build_orto_fyll_ovriga.sh >> "/mnt/f/SPARA/Kartprogram/orto_skane_grans.log" 2>&1 &
cd "$(dirname "$0")"
while pgrep -f "build_orto_(skane_grans|osby_fyll)\.sh" > /dev/null; do sleep 300; done
echo "[$(date +%H:%M:%S)] === luckår Bromölla + Kristianstad startar"
python3 -I build_orto_kommun.py build bromolla "Bromölla kommun" 1272 --min 50 --fyll
python3 -I build_orto_kommun.py build kristianstad "Kristianstads kommun" 1290 --min 50 --fyll
