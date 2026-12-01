#!/bin/bash
# Vektor-topo för resten av Sverige, län för län söderut→norrut (Halland … Norrbotten).
# Gränsfiler grans/lan_<län>.osm hämtas från Windows-PowerShell via Overpass (blockeras från WSL).
#   build_topo10_sverige.sh lista   – sortera gränsfiler + skapa kommunlistor (granska avvikelser)
#   build_topo10_sverige.sh build   – bygg + publicera (hoppar över redan publicerade kommuner)
set -uo pipefail
cd "$(dirname "$0")"
export OSM_USE_CUSTOM_INDEXING=NO
LAN=(N O E I D AB C T U S W X Y Z AC BD)

for L in "${LAN[@]}"; do
  RAW="grans/lan_$L.osm"; SORT="grans/lan_${L}_sort.osm"; LISTA="grans/lan_$L.txt"
  case "${1:-}" in
    lista)
      [ -f "$SORT" ] || python3 -I sort_osm.py "$RAW" "$SORT"
      bash make_kommunlista.sh "$SORT" "$LISTA" "$L" || echo "!!! kommunlista $L ofullständig"
      ;;
    build)
      echo "=== LÄN $L $(date +%H:%M:%S)"
      bash build_topo10_lista.sh "$LISTA" "$SORT"
      ;;
    *) echo "användning: $0 lista|build"; exit 1 ;;
  esac
done
[ "${1:-}" = build ] && echo "=== SVERIGE KLART $(date +%H:%M:%S)"
