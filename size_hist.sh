#!/bin/bash
BASE=ftp://download-opendata.lantmateriet.se
echo "### Haradsekonomiska_Kartan_Sodra (toppniva) ###"
curl -s "$BASE/Haradsekonomiska_kartan/H%C3%A4radsekonomiska_Kartan_S%C3%B6dra/" | head -30
echo
echo "### Generalstabskartan_Sodra (toppniva) ###"
curl -s "$BASE/Generalstabskartan/Generalstabskartan_S%C3%B6dra/" | head -30
