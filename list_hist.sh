#!/bin/bash
BASE=ftp://download-opendata.lantmateriet.se
for d in Haradsekonomiska_kartan Generalstabskartan Ekonomiska_kartan; do
  echo "==================== $d ===================="
  curl -s --list-only "$BASE/$d/" | head -40
  echo
done
