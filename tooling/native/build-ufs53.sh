#!/bin/bash
set -e
cd /private/tmp
python3 mkpaclr75.py
python3 paclr75-build.py
python3 kc-preflight/k27/kc-build273-rebase.py kc-base53.kc piano-paclr75/kernel.macho piano-ufs53.kc --keep $(cat kc-keep53.txt) --native /private/tmp/desc45.json 2>&1 | tail -6
sed 's/ufs47/ufs53/g' repack-ufs47.py > repack-ufs53.py
python3 repack-ufs53.py