# 2026-12-09 the display-server compression switch does not reach the frames: three rounds, the same comp=2

Boot: ul190-pointercadence at 04:12:46, board 169.254.9.199, live args MATCH. Baseline before any
writing (04:16): machdep.piano_dpu_direct_scanout reads hits=0 fallbacks=1265 format=1261,
layout-last=&BGA planes=1 tiled=0 tile=0 comp=2 - the same term the 03:18 note named.

The producer-side switch was tried three times, and each round taught something else.

Round 1 (04:19) wrote CAEnableIOSurfaceCompression. That is not the name the GPU plugin uses: the
plugin asks for plain rows with CA_DISABLE_FRAMEBUFFER_COMPRESSION plus the preference
CAEnableFramebufferCompression (out/deps-mac/AdrenoMetal/NativeAdrenoMetalPlugin.mm:332). The round
also graded nothing: its Counters remote command carried escaped double quotes, which ssh delivers to
the board's sh as an unbalanced quote ("unexpected EOF while looking for matching"), and its Term()
read Groups[3] of a two-group pattern, so every counter it reported was 0.

Between rounds, piano-frametime --fps 120 --seconds 60 --load 16 was run as a frame load (the idle
desktop presents too rarely to grade anything). In 60 s the fallbacks went 1269 -> 4884 and format
1265 -> 4879: 3610 presentations, every one refused on the layout test, about 60 frames per second.
That is the copy thread's real workload, and it is why the pointer and the animations feel the same.

Round 2 (04:24) wrote the right preference in both domains and set the variable with launchctl asuser
501 launchctl setenv, then restarted the display server. The load again ran 60 s: fallbacks
8523 -> 12170 (+3647, 60.8/s), hits stayed 0, comp stayed 2. The delivery was wrong: launchctl print
system | grep -c showed 0 in the system domain and 1 in gui/501, and the display server is a system
daemon, so it started without the variable.

Round 3 (04:28) set it at system scope as well, then restarted the display server. Verified carried:
system domain 1, gui/501 1, and defaults read -g CAEnableFramebufferCompression answers 0. Under the
same 60 s load: hits 0 -> 0, format 8513 -> 12165 (+3652, 60.9/s), fallbacks 8518 -> 12170, and the
surface WindowServer submits still reports comp=2. VERDICT: FAIL.

What the rounds rule out: the switch that would make the display server allocate plain rows is not a
preference or an environment variable that WindowServer reads. The plugin's own setenv only affects
the process that loads the plugin, and the census under /private/var/ngpu/debug still has no
WindowServer entry, so the display server never asks the plugin for anything. The setting belongs to
the allocation, which is what the 03:18 note predicted and what that note asked to look at first:
what a surface the display server did not pick looks like, before code is written against either
theory.

Method note for the next round: ps eww cannot read a process environment on this macOS - a
FOO_PIANO=1 sleep 40 started by the same root shell reads 0 - so a variable's delivery is proven with
launchctl print <domain> | grep -c NAME, and that is what the round prints now.

Reverted at 04:32 (both preferences deleted, both launchd domains unset, display server restarted,
session back to piano); the counters are left as they were read, since the terms are unchanged.

Tooling carried with this note: the remote quoting and the Groups index in
tooling/native/compression-off-round.ps1, the correct key names, the launchd delivery proof, and a
-Load stage that runs piano-frametime so the counters move while the round grades them.
