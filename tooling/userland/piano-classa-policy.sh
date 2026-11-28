#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause-Patent
# Copyright (c) 2026, Leo Zhang. All rights reserved.
# Class A (docs/policy.md 4.1; the list is the NEVER string in tooling/native/piano-policy-agent/piano-policy-agent.sh):
# launchd jobs that cannot do their work on piano and pay for the attempt every time launchd starts them. The policy agent
# refuses to touch them ("class A ... never touched here, also not as a test entry") because they are meant to be off for
# good, and until now nothing actually turned them off: piano-powerlog-policy covers PerfPowerServices and piano-watchdog-policy
# covers watchdogd, and the other seven were only written down.
# Measured on the tablet, boot of 2026-11-29 05:51 (logs/census/census-20261129-061319.txt, the COM5 console capture and
# /Library/Logs/DiagnosticReports as of 06:20): cryptexd has 35 .ips, each one EXC_CRASH/SIGABRT half a second after
# launchd starts it, AppSSODaemon 44, watchdogd 36 and xprotectd exits 1 on each of its on-demand runs (docs/boot-time.md 3.4).
# Every crash costs a spawn, a ReportCrash run and a core-dump denial, and launchd relaunches on its throttle: that is what the
# census sees as 29 xpcproxy runnable at once and pids past 2000 at boot+35 min, with vm.loadavg at 770 / 740 / 620, 0.0 % idle,
# and ps and top unable to walk the process list at all.
# Nothing of Apple's is edited: each job goes behind launchctl's own persistent override and is booted out, the override that
# was in place before us is recorded per label, and --remove puts every one of them back.
# Modes: --apply (idempotent), --check, --remove. Host tests set PIANO_LAUNCHCTL to a stub and PIANO_USERLAND_ROOT for the state
# directory, PIANO_CLASSA_POLICY_NOCHOWN=1 to skip the root-only steps, and PIANO_CLASSA_LABELS to change the list.
# Lines "piano-classa-policy: ..." on stdout.
set -u
umask 077
R=${PIANO_USERLAND_ROOT:-}
LAUNCHCTL=${PIANO_LAUNCHCTL:-launchctl}
STATE=$R/private/var/db/piano-userland/${PIANO_CLASSA_STATE:-classa-policy}
TAG=${PIANO_CLASSA_TAG:-classa1}
DOMAIN=system
MODE=${1:---apply}
LABELS=${PIANO_CLASSA_LABELS:-'com.apple.watchdogd com.apple.security.xprotectd com.apple.mobileactivationd com.apple.PerfPowerServices com.apple.security.cryptexd com.apple.AppSSODaemon com.apple.filesystems.fskitd com.apple.passd com.apple.routined'}
# A second group can bring its own list: PIANO_CLASSA_LABELS_FILE points at a file with one label per line and `#` comments, so
# the reasons stay next to the labels. The state directory and the printed tag are separate knobs for the same reason - two units
# running this one script must not overwrite each other's receipts.
if [ -n "${PIANO_CLASSA_LABELS_FILE:-}" ]; then
  [ -r "$PIANO_CLASSA_LABELS_FILE" ] || { echo "piano-classa-policy: FAIL cannot read $PIANO_CLASSA_LABELS_FILE"; exit 1; }
  LABELS=$(sed -e 's/#.*//' -e '/^[[:space:]]*$/d' "$PIANO_CLASSA_LABELS_FILE" | tr '\n' ' ')
fi
say() { echo "piano-classa-policy: $*"; logger -t piano-classa-policy "$*" 2>/dev/null || true; }
status() {
  say "$*"
  mkdir -p "$STATE" 2> /dev/null
  printf '%s\n' "$*" > "$STATE/status.new" 2> /dev/null && mv -f "$STATE/status.new" "$STATE/status"
}
fail() { status "FAIL $*"; exit 1; }
loaded() { $LAUNCHCTL print "$DOMAIN/$1" > /dev/null 2>&1; }
# One print-disabled call for the whole domain, matched label by label rather than as a regexp; a failed print is an error,
# never an absent/default override, and a label absent from the answer is `default` (launchd's own word for "no override").
overrides() { $LAUNCHCTL print-disabled "$DOMAIN" 2> /dev/null; }
override_of() { printf '%s\n' "$1" | awk -v l="\"$2\"" '$1 == l && $3 != "" { v = $3; sub(/;.*/, "", v); if (v == "disabled") v = "true"; else if (v == "enabled") v = "false"; print v; found = 1 } END { if (!found) print "default" }'; }
case "$MODE" in --install|--apply|--check|--remove) ;; *) say 'invalid mode'; exit 2 ;; esac
if [ "$MODE" = --install ]; then
  [ "$(id -u)" = 0 ] || [ "${PIANO_CLASSA_POLICY_NOCHOWN:-0}" = 1 ] || { say 'FAIL install requires root'; exit 1; }
  [ ! -L "$STATE" ] || { say 'FAIL state directory is a symlink'; exit 1; }
  mkdir -p "$STATE" && chmod 700 "$STATE" || exit 1
  exec "$0" --apply
fi
case "$MODE" in --apply|--check) ;; esac
if [ "$MODE" = --remove ] && [ ! -d "$STATE" ]; then
  say 'RESTORED nothing was recorded'; exit 0
fi
[ -n "$LABELS" ] || fail 'no labels to manage'
all=$(overrides) || fail 'cannot read the disabled state'
if [ "$MODE" = --check ]; then
  bad=0
  still=0
  for label in $LABELS; do
    current=$(override_of "$all" "$label")
    case "$current" in true|disabled) ;; *) say "FAIL $label override=$current"; bad=$((bad + 1)) ;; esac
    loaded "$label" && { say "note $label is still running this session (claims hold it); the override keeps it off next boot"; still=$((still + 1)); }
  done
  [ "$bad" = 0 ] || exit 1
  say "PASS disabled=on still-loaded=$still labels=$(printf '%s\n' $LABELS | grep -c '[^[:space:]]') policy=$TAG"
  exit 0
fi
if [ "$MODE" = --remove ]; then
  [ -f "$STATE/original" ] || { say 'RESTORED nothing was recorded'; exit 0; }
  bad=0
  while IFS="	" read -r label prior; do
    [ -n "$label" ] || continue
    case "$prior" in disabled) prior=true ;; enabled) prior=false ;; esac
    case "$prior" in true|false|default) ;; *) fail "invalid original for $label; receipt kept" ;; esac
    if [ "$prior" = true ]; then
      $LAUNCHCTL disable "$DOMAIN/$label" || fail "restoring the original disable of $label failed"
    else
      $LAUNCHCTL enable "$DOMAIN/$label" || fail "enabling $label failed; receipt kept"
    fi
    all=$(overrides) || fail 'cannot read back the restored override'
    current=$(override_of "$all" "$label")
    case "$prior:$current" in
      true:true|true:disabled) ;;
      *:false|*:enabled) [ "$prior" = true ] && fail "restored $label is $current, but it was disabled before us" ;;
      default:default) ;;
      *) fail "restored $label is $current, expected $prior" ;;
    esac
    loaded "$label" && $LAUNCHCTL kickstart -p "$DOMAIN/$label" > /dev/null 2>&1
  done < "$STATE/original"
  [ "$bad" = 0 ] || exit 1
  say 'RESTORED overrides put back as they were policy=$TAG'
  exit 0
fi
mkdir -p "$STATE" 2> /dev/null
i=0
until mkdir "$STATE/lock" 2> /dev/null; do
  i=$((i + 1)); [ "$i" -lt 25 ] || { say 'FAIL state is locked; retry without deleting its lock'; exit 1; }
  sleep 0.2
done
trap 'rmdir "$STATE/lock" 2> /dev/null || true' EXIT HUP INT TERM
[ -f "$STATE/original" ] || : > "$STATE/original"
changed=0
still=0
for label in $LABELS; do
  current=$(override_of "$all" "$label")
  grep -qF "$label$(printf '\t')" "$STATE/original" 2> /dev/null || printf '%s\t%s\n' "$label" "$current" >> "$STATE/original"
  case "$current" in true|disabled) ;; *)
    $LAUNCHCTL disable "$DOMAIN/$label" || fail "disabling $label failed"
    all=$(overrides) || fail "cannot read back the override of $label"
    [ "$(override_of "$all" "$label")" = true ] || fail "$label did not take the override"
    changed=$((changed + 1))
  ;;
  esac
  # A service with active claims survives bootout: launchd keeps it until the claims drop and returns success anyway. The durable
  # part is the override, which is verified just above and keeps the job from starting at next boot, so a running instance here is
  # reported rather than treated as a failed apply (measured 2026-11-29: com.apple.softwareupdated, active count 7).
  if loaded "$label"; then
    $LAUNCHCTL bootout "$DOMAIN/$label" > /dev/null 2>&1
    loaded "$label" && { say "note $label is still running this session (claims hold it); the override keeps it off next boot"; still=$((still + 1)); }
  fi
done
all=$(overrides) || fail 'cannot re-read the disabled state'
for label in $LABELS; do
  case "$(override_of "$all" "$label")" in true|disabled) ;; *) fail "$label is not disabled at the end" ;; esac
done
say "PASS disabled=on still-loaded=$still newly-disabled=$changed labels=$(printf '%s\n' $LABELS | grep -c '[^[:space:]]') policy=$TAG"
exit 0
