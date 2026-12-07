#!/bin/bash
set -e
cd /private/tmp
python3 kc-preflight/k27/kc-build273-rebase.py kc-base53.kc piano-paclr72/kernel.macho piano-ufs50.kc --keep $(cat kc-keep53.txt) --native /private/tmp/desc45.json 2>&1 | tail -6
sed 's/ufs47/ufs50/g' repack-ufs47.py > repack-ufs50.py
python3 repack-ufs50.py