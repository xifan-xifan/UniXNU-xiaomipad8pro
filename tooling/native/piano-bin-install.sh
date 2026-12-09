#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Make the root volume's multi-linked userland binaries runnable on the board again.
#
# Every file on / with more than one link (407 of them under bin, sbin, usr/bin, usr/sbin and usr/libexec) has a directory
# entry, correct size, mode and link count, and cannot be opened: open() answers ENOENT, so exec answers 127 and grep, ioreg,
# pgrep, rm, ln, chown, mount, uptime, base64, unzip and python3 are missing in practice. Single-linked files in the same
# directories open fine, files with many links that the SystemOS layer carries open fine, and the same objects open fine from
# the same APFS volume mounted plainly on the Mac, so what fails is the read-only union the k27 kernel puts at /: a name whose
# data record is shared by several names never reaches the object record. See
# docs/results-2026-12-10-every-multi-linked-file-on-the-root-volume-answers-enoent.md.
#
# This script reads the real bytes off the 27.3 OS volume on the build Mac and lays them under
# /private/var/piano-bin/<dir>/<name> on the board's Data volume, where the names are readable and executable. The root volume
# is not touched, the copies are byte-identical to the originals, and the fix survives reboots because Data is the store.
# Callers put the five directories on PATH; nothing else changes. Re-running is harmless.
#
#   sudo tooling/native/piano-bin-install.sh /tmp/os root@192.168.31.98        # PORT/KEY: env, see below
#
# /tmp/os is the 27.3 OS volume mounted read-only: sudo mount_apfs -o ro /dev/diskNs1 /tmp/os
# The board is reached from this Mac the way tooling/native/board-tunnel.ps1 reaches it (or directly, ssh root@<board> -p 2222).
set -euo pipefail
OSM=${1:?usage: piano-bin-install.sh OS_VOLUME_MOUNT TARGET}; shift
TGT=${1:?usage: ... TARGET}; shift
PORT=${PORT:-2222} KEY=${KEY:-$HOME/.ssh/piano-board}
OPTS=(-p "$PORT" -i "$KEY" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes -o LogLevel=ERROR)
[ -d "$OSM/bin" ] || { echo "$OSM is not a mounted macOS system volume" >&2; exit 1; }
D=$(mktemp -d /tmp/pbin.XXXXXX); trap 'rm -rf "$D"' EXIT
(cd "$OSM" && find bin sbin usr/bin usr/sbin usr/libexec -type f -links +1 > "$D/list.txt" 2>/dev/null) || true   # find exits 1 on entries a plain user cannot stat
N=$(sed -n '$=' "$D/list.txt")
sudo tar -cf "$D/pbin.tar" -C "$OSM" -T "$D/list.txt"
echo "materializing $N files, $(( $(stat -f%z "$D/pbin.tar") / 1048576 )) MiB, to $TGT"
scp -P "$PORT" -i "$KEY" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes -o LogLevel=ERROR "$D/pbin.tar" "$TGT:/tmp/pbin.tar"
ssh "${OPTS[@]}" "$TGT" 'mkdir -p /private/var/piano-bin && cd /private/var/piano-bin && /usr/bin/tar -xf /tmp/pbin.tar && chmod -R a+rX /private/var/piano-bin && echo installed'
ssh "${OPTS[@]}" "$TGT" 'PATH=/private/var/piano-bin/bin:/private/var/piano-bin/sbin:/private/var/piano-bin/usr/bin:/private/var/piano-bin/usr/sbin:/private/var/piano-bin/usr/libexec:$PATH; command -v grep ioreg pgrep rm; ioreg -l | grep -c IOKit && echo RESCUE-BIN-OK'
echo 'PATH prefix: /private/var/piano-bin/{bin,sbin,usr/bin,usr/sbin,usr/libexec}'
