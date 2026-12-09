#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# One ssh call to the board, from the build Mac, with the rescue bin first on PATH.
#
# The root volume cannot serve a file that several names share (open() answers ENOENT, so the board's own grep, ioreg, pgrep,
# rm, chown and python3 do not run: docs/results-2026-12-10-every-multi-linked-file-on-the-root-volume-answers-enoent.md).
# tooling/native/piano-bin-install.sh lays those bytes on the Data volume, and this wrapper is what puts them in front of the
# broken /usr/bin, so a probe run through it reads numbers instead of empty output.
#
#   ~/Codex/pb.sh "ioreg -l | grep -c IOKit"
#   BOARD=192.168.31.77 ~/Codex/pb.sh uptime        (the board moved)
#
# Install on the Mac: scp tooling/native/board-ssh.sh mac-lan:~/Codex/pb.sh && ssh mac-lan chmod +x ~/Codex/pb.sh
# The board answers mac-lan at once; from Windows the same path is tooling/native/board-tunnel.ps1.
# Keep the ssh call on one line: a trailing backslash here has already turned the host argument into a bare backslash once.
PBIN=/private/var/piano-bin
PATH_PREFIX=$PBIN/bin:$PBIN/sbin:$PBIN/usr/bin:$PBIN/usr/sbin:$PBIN/usr/libexec:/usr/bin:/bin:/usr/sbin:/sbin
BOARD=${BOARD:-192.168.31.98}
CMD="$*"
exec ssh -i "$HOME/.ssh/piano-board" -p 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=12 "root@$BOARD" "PATH=$PATH_PREFIX; $CMD"
