#!/bin/bash
set -e
cd /private/tmp
python3 mkpaclr76.py
python3 paclr76-build.py
python3 kc-preflight/k27/kc-build273-rebase.py kc-base53.kc piano-paclr76/kernel.macho piano-ufs54.kc --keep $(cat kc-keep53.txt) --native /private/tmp/desc45.json 2>&1 | tail -6
sed 's/ufs47/ufs54/g' repack-ufs47.py > repack-ufs54.py
python3 repack-ufs54.py
