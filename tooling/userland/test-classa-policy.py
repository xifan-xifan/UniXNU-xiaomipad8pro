#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause-Patent
"""Host test of piano-classa-policy.sh against a launchctl stub on a temporary fake root; no tablet and no Apple files."""
import os
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
SCRIPT = HERE / 'piano-classa-policy.sh'
LABELS = ['com.apple.watchdogd', 'com.apple.security.xprotectd', 'com.apple.mobileactivationd',
          'com.apple.PerfPowerServices', 'com.apple.security.cryptexd', 'com.apple.AppSSODaemon',
          'com.apple.filesystems.fskitd', 'com.apple.passd', 'com.apple.routined']

STUB = '''#!/bin/sh
state=$STUB_STATE
has() { grep -qxF "$1" "$state/$2" 2> /dev/null; }
note() { grep -qxF "$1" "$state/labels" 2> /dev/null || printf '%s\\n' "$1" >> "$state/labels"; }
add() { mkdir -p "$state"; printf '%s\\n' "$1" >> "$state/$2"; }
del() { { [ -f "$state/$2" ] && grep -vxF "$1" "$state/$2" > "$state/$2.new"; } 2> /dev/null
        mv -f "$state/$2.new" "$state/$2" 2> /dev/null || : > "$state/$2"; }
cmd=$1; shift
case "$cmd" in
  print) has "$1" loaded && exit 0; exit 3 ;;
  print-disabled)
    printf '%s\\n' '{'
    while read -r l; do [ -n "$l" ] || continue
      if has "$l" disabled; then printf '  "%s" => disabled\\n' "$l"; fi
      if has "$l" enabled; then printf '  "%s" => enabled\\n' "$l"; fi
    done < "$state/labels"
    printf '%s\\n' '}'
    exit 0 ;;
  disable) l="${1#system/}"; note "$l"; add "$l" disabled; del "$l" enabled ;;
  enable) l="${1#system/}"; note "$l"; add "$l" enabled; del "$l" disabled ;;
  bootout) del "$1" loaded ;;
  kickstart) exit 0 ;;
  *) exit 0 ;;
esac
'''


def main():
    assert SCRIPT.is_file(), SCRIPT
    with tempfile.TemporaryDirectory(prefix='classa-policy-') as temporary:
        tmp = Path(temporary)
        root = tmp / 'root'
        state = tmp / 'stub'
        state.mkdir()
        (state / 'labels').write_text('\n'.join(LABELS) + '\n')
        bin_ = tmp / 'bin'
        bin_.mkdir()
        stub = bin_ / 'launchctl'
        stub.write_text(STUB)
        stub.chmod(0o755)
        env = {**os.environ, 'PATH': f'{bin_}:{os.environ["PATH"]}', 'STUB_STATE': str(state),
               'PIANO_USERLAND_ROOT': str(root), 'PIANO_CLASSA_POLICY_NOCHOWN': '1'}
        receipt = root / 'private/var/db/piano-userland/classa-policy'

        def run(*args, expect=0, env_extra=None):
            e = dict(env)
            e.update(env_extra or {})
            p = subprocess.run(['/bin/sh', str(SCRIPT), *args], env=e, capture_output=True, text=True)
            out = p.stdout + p.stderr
            assert p.returncode == expect, f'{args}: rc {p.returncode}\n{out}'
            return out

        def disabled_set():
            out = subprocess.run(['/bin/sh', str(stub), 'print-disabled', 'system'],
                                 env=env, capture_output=True, text=True).stdout
            return {ln.split('"')[1] for ln in out.splitlines() if '=> disabled' in ln}

        # Before us: two jobs already disabled, one explicitly enabled, the rest with no override.
        (state / 'disabled').write_text('com.apple.watchdogd\ncom.apple.PerfPowerServices\n')
        (state / 'enabled').write_text('com.apple.passd\n')
        # And three of them are loaded right now.
        (state / 'loaded').write_text('system/com.apple.security.cryptexd\nsystem/com.apple.AppSSODaemon\n'
                                      'system/com.apple.security.xprotectd\n')

        out = run('--apply')
        assert 'PASS' in out and 'newly-disabled=7' in out, out
        assert disabled_set() == set(LABELS), 'not every class-A label took the override'
        assert not (state / 'loaded').read_text().split(), 'a class-A job survived bootout'
        lines = (receipt / 'original').read_text().splitlines()
        assert len(lines) == len(LABELS), lines
        original = dict(ln.split('\t') for ln in lines)
        assert original['com.apple.watchdogd'] == 'true', original
        assert original['com.apple.passd'] == 'false', original
        assert original['com.apple.security.cryptexd'] == 'default', original

        out = run('--check')
        assert 'PASS' in out and f'labels={len(LABELS)}' in out, out

        out = run('--apply')
        assert 'newly-disabled=0' in out, f'the second apply is not idempotent: {out}'

        out = run('--remove')
        assert 'RESTORED' in out, out
        after = disabled_set()
        assert after == {'com.apple.watchdogd', 'com.apple.PerfPowerServices'}, after
        run('--check', expect=1)

        # A label list of its own, as a test entry would use.
        out = run('--apply', env_extra={'PIANO_CLASSA_LABELS': 'com.apple.routined com.apple.passd'})
        assert 'newly-disabled=2' in out, out

        # A receipt that does not parse is kept rather than overwritten.
        run('--apply')
        (receipt / 'original').write_text('com.apple.passd\tnot-a-state\n')
        run('--remove', expect=1)
        assert (receipt / 'original').is_file(), 'the receipt was dropped on a failed restore'

        # A receipt written before the read-back fix holds launchd's own words; a restore still puts them back.
        run('--apply')
        (receipt / 'original').write_text('com.apple.watchdogd\tdisabled\ncom.apple.passd\tenabled\n'
                                          'com.apple.routined\tdefault\n')
        out = run('--remove')
        assert 'RESTORED' in out, out
        # Only the three labels in that receipt are put back; the rest stay as --apply left them.
        assert disabled_set() == set(LABELS) - {'com.apple.passd', 'com.apple.routined'}, disabled_set()
        # A second unit on the same script: its own list file with comments, its own receipt directory and its own tag.
        labels_file = tmp / 'idle.txt'
        labels_file.write_text('# accessory firmware, nothing to update\ncom.apple.uarpd\n\ncom.apple.cloudd   # no account\n')
        env2 = {**env, 'PIANO_CLASSA_LABELS_FILE': str(labels_file), 'PIANO_CLASSA_STATE': 'idle-quiet-policy',
                'PIANO_CLASSA_TAG': 'idlequiet1'}
        out = run('--apply', env_extra=env2)
        assert 'newly-disabled=2' in out and 'policy=idlequiet1' in out, out
        assert (root / 'private/var/db/piano-userland/idle-quiet-policy/original').is_file(), 'the second receipt went elsewhere'
        assert disabled_set() >= {'com.apple.uarpd', 'com.apple.cloudd'}, disabled_set()
        out = run('--check', env_extra=env2)
        assert 'policy=idlequiet1' in out, out
        # An unreadable list is a refusal, not an empty list: an empty list would mean "disable nothing" and look like success.
        out = run('--apply', env_extra={**env2, 'PIANO_CLASSA_LABELS_FILE': str(tmp / 'missing.txt')}, expect=1)
        assert 'cannot read' in out, out
        print('piano-classa-policy: host test passes')
        return 0


if __name__ == '__main__':
    sys.exit(main())
