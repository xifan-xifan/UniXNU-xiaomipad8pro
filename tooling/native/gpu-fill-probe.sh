#!/bin/sh
# One GPU fill sample for tooling/native/gpu-fill-watch.ps1.
#   pool    the write-combined BO pool: in use / reserved at boot, plus the scattered wired BOs outside it and the imports
#   bo      live BO counts on the two paths: pool-backed n/backed, direct (mapped) n/backed, and cumulative direct failures
#   xnu     pages XNU has wired and has free, so a climb in the scattered column is measurable from two sides
#   load    uptime, load average, top two CPU holders
# A leak shows as a slope with nothing running; a pool that never empties shows as in-use pinned at the top while backed falls.
sysctl -n machdep.piano_gpu_paged | head -1 | grep -oE "pool=[0-9]+/[0-9]+M|owned-mapped=[0-9]+M|imports=[0-9]+M" | paste -sd" " -
sysctl -n machdep.piano_gpu_paged | grep -E "alloc (pool|mapped) " | grep -oE "alloc [a-z]+|fails=[0-9]+|n=[0-9]+|backed=[0-9]+" | paste -sd" " - | cut -c1-120
vm_stat | awk '/wired/{w=$4} /free:/{f=$3} END{printf "wired-pages=%s free-pages=%s\n", w, f}'
uptime | tr -d "\r" | cut -c6-46
ps -arcwwwxo pcpu=,comm= | head -2 | tr "\r\n" "|" | cut -c1-64
