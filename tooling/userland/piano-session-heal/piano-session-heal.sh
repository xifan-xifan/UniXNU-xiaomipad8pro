#!/bin/sh
# piano-session-heal: bring the Aqua session back without a hand on the unit.
#
# WindowServer dies now and then inside the Metal-to-Vulkan encode thread
# (docs/results-2026-12-12-the-windowserver-crashes-all-land-on-the-metal-encode-thread.md). SkyLight starts a new
# WindowServer, so the panel lights up again, but the session does not come back on its own: loginwindow parks on the login
# panel with no console user, and nothing short of a password typed on the glass resumes it. Measured on ul241 on
# 2026-12-12 08:17: killing WindowServer left console=root with no Dock or Finder, and restarting loginwindow - which does
# run, loginwindow's pid changed and its log says setAtLoginwindow to 1 - never attempted auto-login, so the unit sat there
# for the ten minutes we watched it. Auto-login *does* run at boot, so the heal is a reboot: about ninety seconds with no
# hand on the unit instead of an indefinite park.
#
# Healthy is the read session-gate.ps1 makes: the console belongs to the auto-login user and Finder is running. The reboot is
# budgeted per boot in /var/run/piano-session-heal.state, so a session that cannot stay up cannot loop the machine.
#
#   piano-session-heal          watch and heal (launchd's job)
#   piano-session-heal status   print the read and exit
set -u

LOG=/var/log/piano-session-heal.log
STATE=/var/run/piano-session-heal.state
INTERVAL=10          # seconds between checks
NEED=6               # consecutive unhealthy checks (60 s) before acting: past any normal re-login
BOOT_GRACE=240       # auto-login is still arriving inside this window
HEAL_GAP=300         # seconds between two heals
MAX_PER_BOOT=3       # reboots per boot; after this the unit waits for a host

say() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >>"$LOG"; }
boot_sec() { sysctl -n kern.boottime | awk '{print $4 + 0}'; }
want_user() { defaults read /Library/Preferences/com.apple.loginwindow autoLoginUser 2>/dev/null | head -1; }

read -r pboot pheals plast <"$STATE" 2>/dev/null || true

if [ "${1:-}" = status ]; then
  now=$(date +%s); bs=$(boot_sec); want=$(want_user); who=$(stat -f %Su /dev/console 2>/dev/null)
  echo "console=${who:-none} want=${want:-none} finder=$(pgrep -x Finder | head -1) up=$((now - bs))s state=${pboot:-?}:${pheals:-0}:${plast:-0}"
  exit 0
fi

miss=0
reported=0
warned=0
say "start: interval=${INTERVAL}s need=${NEED} grace=${BOOT_GRACE}s gap=${HEAL_GAP}s budget=${MAX_PER_BOOT}/boot"

while :; do
  now=$(date +%s)
  bs=$(boot_sec)
  up=$((now - bs))
  want=$(want_user)
  who=$(stat -f %Su /dev/console 2>/dev/null)

  if [ "$who" = "$want" ] && [ -n "$want" ] && pgrep -x Finder >/dev/null 2>&1; then
    miss=0
    if [ "$reported" = 0 ]; then
      say "session back: console=$who finder=up up=${up}s"
      reported=1
    fi
  else
    miss=$((miss + 1))
    if [ -z "$want" ] && [ "$warned" = 0 ]; then
      say "no autoLoginUser in com.apple.loginwindow: a reboot would land on the same panel, so no heal"
      warned=1
    fi
  fi

  set -- $(cat "$STATE" 2>/dev/null)
  if [ "${1:-}" = "$bs" ]; then heals=${2:-0}; last=${3:-0}; else heals=0; last=0; fi

  if [ "$miss" -ge "$NEED" ] && [ -n "$want" ] && [ "$up" -ge "$BOOT_GRACE" ] &&
     [ "$heals" -lt "$MAX_PER_BOOT" ] && [ $((now - last)) -ge "$HEAL_GAP" ]; then
    say "heal: console=${who:-none} want=$want miss=$miss up=${up}s heals=$heals - rebooting, auto-login runs at boot"
    echo "$bs $((heals + 1)) $now" >"$STATE"
    sync
    shutdown -r now
    miss=0
  elif [ "$miss" -ge "$NEED" ] && [ "$heals" -ge "$MAX_PER_BOOT" ] && [ "$warned" = 0 ]; then
    say "budget spent: session gone for $((miss * INTERVAL)) s with $heals heals this boot - leaving it for a host"
    warned=1
  fi
  echo "$bs $heals $last" >"$STATE"
  sleep "$INTERVAL"
done