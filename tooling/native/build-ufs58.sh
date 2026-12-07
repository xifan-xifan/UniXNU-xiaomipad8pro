#!/bin/bash
set -e
cd /private/tmp
python3 mkpaclr80.py
python3 paclr80-build.py
python3 kc-preflight/k27/kc-build273-rebase.py kc-base53.kc piano-paclr80/kernel.macho piano-ufs58.kc --keep $(cat kc-keep53.txt) --native /private/tmp/desc45.json 2>&1 | tail -6
sed 's/ufs47/ufs58/g' repack-ufs47.py > repack-ufs58.py
python3 repack-ufs58.py



