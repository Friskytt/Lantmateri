#!/bin/bash
B="ftp://download-opendata.lantmateriet.se/Generalstabskartan"
S="$B/Generalstabskartan_S%C3%B6dra"
echo "=== Generalstabskartan rot ==="
curl -s "$B/"
echo
echo "=== Sodra rot: icke-J243-poster (metadata/index?) ==="
curl -s "$S/" | grep -viE " J243" | head -20
echo
echo "=== ett J243-blads fulla innehall ==="
curl -s "$S/J243-6-1/"
echo
echo "=== finns fler filer per blad (versioner)? J243-6-* ==="
curl -s --list-only "$S/" | grep -E "^J243-6-" | head
