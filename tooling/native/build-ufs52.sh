#!/bin/bash
set -e
cd /private/tmp
python3 mkpaclr74.py
python3 paclr74-build.py
python3 kc-preflight/k27/kc-build273-rebase.py kc-base53.kc piano-paclr74/kernel.macho piano-ufs52.kc --keep $(cat kc-keep53.txt) --native /private/tmp/desc45.json 2>&1 | tail -6
sed 's/ufs47/ufs52/g' repack-ufs47.py > repack-ufs52.py
python3 repack-ufs52.py