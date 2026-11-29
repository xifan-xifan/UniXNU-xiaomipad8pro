#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause-Patent
# Copyright (c) 2026, Leo Zhang. All rights reserved.
# piano-login-idle: the system-wide screensaver idle time, so the lock window stops powering the panel off thirty seconds after every
# wake. Seen 2026-11-29 twice in pmset -g log (15:53:41 on -> 15:54:12 off, 15:58:11 -> 15:58:41) with `pmset` displaysleep 0 on both
# sources, no screensaver configured for the user, and a PreventUserIdleDisplaySleep assertion held (caffeinate -d): the request comes
# from WindowServer (`request_power_change fId 17 ... powerstate 0 fdisplaytype 1` -> `NativeGopDisplay: display off` ->
# `PianoBacklight: display power: system 1, WindowServer 0: off`), and the panel being off also mutes the touch screen, which follows
# piano-display-power. Which domain the window obeys was isolated on the tablet by taking each away: the owner's own
# /Users/piano/Library/Preferences/com.apple.screensaver has had idleTime 0 since 2026-11-27 and the panel slept anyway, and with the
# ByHost plist of root taken away the panel stayed lit - the file that matters is the system-wide one, below.
# idleTime is written only where the domain has none (an owner's value, here or in a nearer domain, is kept); every other key of the
# file is left as it is. Installed as /usr/local/libexec/piano-login-idle and run by the one-shot LaunchDaemon
# com.unixnu.piano-login-idle (RunAtLoad, LaunchOnlyOnce: once per boot; nothing to do once idleTime is there).
# Lines go to the system log: log show --last 1h --predicate 'process == "logger"' | grep piano-login-idle
# Host tests (tooling/userland/test-stage.py): PIANO_USERLAND_ROOT stands for /; logger comes from PATH.
set -u
R=${PIANO_USERLAND_ROOT:-}
DOMAIN=$R/Library/Preferences/com.apple.screensaver
IDLE=0

say() {
  echo "piano-login-idle: $*"
  logger -t piano-login-idle "$*" 2> /dev/null || true
}

# on_disk: idleTime in the file itself (cfprefsd writes it out; a write it could not store still reads back through it)
on_disk() { plutil -extract idleTime raw -o - "$DOMAIN.plist" > /dev/null 2>&1; }

[ -d "$R/Library/Preferences" ] || { say "no $R/Library/Preferences: nothing written"; exit 1; }
if have=$(defaults read "$DOMAIN" idleTime 2> /dev/null); then
  if [ "$have" = "$IDLE" ]; then
    say "idleTime is $IDLE already"
  else
    say "idleTime is $have (the owner's): kept"
  fi
  exit 0
fi
if ! defaults write "$DOMAIN" idleTime -int "$IDLE" 2> /dev/null || [ "$(defaults read "$DOMAIN" idleTime 2> /dev/null)" != "$IDLE" ]; then
  say "idleTime could not be written (idleTime is not a number?): the file is left as it is"
  exit 1
fi
n=0
until on_disk; do
  n=$((n + 1))
  [ "$n" -lt 10 ] || { say "idleTime reads back but is not in $DOMAIN.plist: not stored"; exit 1; }
  sleep 1
done
say "idleTime set to $IDLE: the lock window no longer sleeps the panel after its default idle time"
exit 0
