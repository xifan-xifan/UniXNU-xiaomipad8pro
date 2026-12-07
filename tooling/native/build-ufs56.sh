#!/bin/bash
set -e
cd /private/tmp
python3 mkpaclr78.py
python3 paclr78-build.py
python3 kc-preflight/k27/kc-build273-rebase.py kc-base53.kc piano-paclr78/kernel.macho piano-ufs56.kc --keep $(cat kc-keep53.txt) --native /private/tmp/desc45.json 2>&1 | tail -6
sed 's/ufs47/ufs56/g' repack-ufs47.py > repack-ufs56.py
python3 repack-ufs56.py

