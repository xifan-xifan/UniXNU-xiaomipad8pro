#!/bin/bash
set -e
cd /private/tmp
python3 mkpaclr79.py
python3 paclr79-build.py
python3 kc-preflight/k27/kc-build273-rebase.py kc-base53.kc piano-paclr79/kernel.macho piano-ufs57.kc --keep $(cat kc-keep53.txt) --native /private/tmp/desc45.json 2>&1 | tail -6
sed 's/ufs47/ufs57/g' repack-ufs47.py > repack-ufs57.py
python3 repack-ufs57.py


