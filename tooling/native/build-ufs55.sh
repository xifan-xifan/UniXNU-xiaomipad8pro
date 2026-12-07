#!/bin/bash
set -e
cd /private/tmp
python3 mkpaclr77.py
python3 paclr77-build.py
python3 kc-preflight/k27/kc-build273-rebase.py kc-base53.kc piano-paclr77/kernel.macho piano-ufs55.kc --keep $(cat kc-keep53.txt) --native /private/tmp/desc45.json 2>&1 | tail -6
sed 's/ufs47/ufs55/g' repack-ufs47.py > repack-ufs55.py
python3 repack-ufs55.py
