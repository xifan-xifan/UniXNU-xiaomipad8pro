#!/usr/bin/env python3
"""Push one file to the tablet's native macOS over PianoDwc3's USB user pipe (Windows end).

The pipe is a root zsh on an ACM function. Files go out as base64 in short printf groups, and a group's exit status is its
receipt: the command that appended the bytes also tests the staged length, so the answer arrives as a status rather than as
text. Nothing is renamed into place until the whole file hashes right. The Mac end of the same link is
tooling/native/usb-console.py; this is the Windows end, which needs neither fcntl nor ioreg.

  win-push-file.py [--port COM6] [--line 60] [--per-marker 3] [--resume] [--mode 755] FILE DEST

Sized the way it is because of what this unit did on 2026-12-08: one host write of ~700 bytes (a single base64 line, and again
with 40 short lines in a ~3.4 KB write) stopped the user pipe reading for the rest of the boot, twice, with the console stream
both on and off, and only a reboot brought it back. Groups of three short lines (~285 bytes) went through by the hundred, so
that is a group, the bytes are sent without waiting between them, and --resume picks up where a dead pipe left off because
/var/tmp survives the reboot that revives it.

Reachability decides the tool, not taste: when the USB network answers ssh (tooling/native/board-address.ps1), scp moves a
megabyte in a fraction of a second and this script is only the fallback for a boot where ssh is not there - a kext that
broke the network function, a userland stage that never started sshd, or an install that will not get past the login
window. Everything here reads through the exit status because the shell's prompt redraw scatters ANSI escape letters
through the reply text: a count read back as characters is split as often as not (measured with three line lengths on
2026-12-08), while `test -ge` answers in a channel the redraw cannot touch.
"""
import argparse, base64, hashlib, re, serial, sys, time

MARK = re.compile(r"__PIANOPIPE_(\d+)__(\d+)".encode())


class Pipe:
    """One handle on the user pipe, with a receive accumulator.

    The guest echoes every character it is handed and redraws its prompt, so bytes come back at us whether or not we asked.
    A sender that writes and then stops reading is what stopped this unit's pipe (2026-12-08, three times): the gadget's read
    side backs up and the shell never sees the next line. Everything therefore goes through pump(), which keeps the direction
    drained even while we are only feeding.
    """

    def __init__(self, port):
        self.s = serial.Serial(port, 115200, timeout=0.05)
        self.rx = b''
        self.token = int(time.time()) % 1000000
        self.pump(0.3)

    def pump(self, seconds):
        end = time.monotonic() + seconds
        while time.monotonic() < end:
            chunk = self.s.read(65536)
            if chunk:
                self.rx += chunk
                if len(self.rx) > 1 << 20:
                    self.rx = self.rx[-65536:]
            else:
                time.sleep(0.002)
        return self.rx

    def status(self, command, timeout=30):
        """Run one command and return its exit status, or None if the pipe did not answer.

        Text replies are deliberately not offered: the redraw makes them unreliable, and every decision here is a yes/no.
        """
        self.rx = b''
        marker = "printf '__PIANOPIPE_" + str(self.token) + "__%d\\n' $?" + chr(10)
        self.s.write((command.rstrip(chr(10)) + chr(10) + marker).encode())
        end = time.monotonic() + timeout
        while time.monotonic() < end:
            self.pump(0.1)
            m = MARK.search(self.rx)
            if m and ('__PIANOPIPE_%d__' % self.token).encode() in self.rx:
                return int(m.group(2))
        return None

    def feed(self, text, quiet=0.05):
        "Bytes out with the receive side kept drained, which is what a long push needs."
        self.s.write(text.encode())
        self.pump(quiet)


def staged(p, tmp):
    """How many bytes the staged file holds, read as yes/no answers rather than as text."""
    if p.status('test -f %s' % tmp, 15) != 0:
        return 0
    lo, hi = 0, 1 << 31
    while lo + 1 < hi:
        mid = (lo + hi) // 2
        got = p.status('test $(wc -c < %s) -ge %d' % (tmp, mid), 15)
        if got is None:
            return -1
        if got == 0:
            lo = mid
        else:
            hi = mid
    return lo


def main():
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument('--port', default='COM6')
    a.add_argument('--line', type=int, default=60, help='base64 characters per printf line')
    a.add_argument('--per-marker', type=int, default=3, help='base64 lines per command')
    a.add_argument('--resume', action='store_true', help='keep a staged partial file and continue from its length')
    a.add_argument('--mode', default='755')
    a.add_argument('file')
    a.add_argument('dest')
    args = a.parse_args()
    raw = open(args.file, 'rb').read()
    want = hashlib.sha256(raw).hexdigest()
    b64 = base64.b64encode(raw).decode()
    step = max(1, args.line) * max(1, args.per_marker)

    p = Pipe(args.port)
    if p.status('echo alive', 15) != 0:
        print('the user pipe does not answer; a reboot is what revives it', file=sys.stderr)
        return 3
    tmp = '/var/tmp/wp%s' % want[:10]   # stable per file, so --resume finds what a dead pipe left behind
    start = 0
    if args.resume:
        start = staged(p, tmp)
        if start < 0:
            print('the pipe died while the staged length was being read', file=sys.stderr)
            return 4
    else:
        p.status('rm -f %s %s.out' % (tmp, tmp), 15)
    if start % 4 or start > len(b64):
        print('staged length %d is not a prefix of this file; starting over' % start, file=sys.stderr)
        p.status('rm -f %s' % tmp, 15)
        start = 0
    start -= start % 4
    began = time.monotonic()
    sent = start

    while sent < len(b64):
        asked = min(sent + step, len(b64))
        body = ';'.join("printf %%s %s >> %s" % (b64[k:k + args.line], tmp) for k in range(sent, asked, args.line))
        rc = p.status(body + '; test $(wc -c < %s) -ge %d' % (tmp, asked), 30)
        if rc is None:
            print('the pipe stopped answering with %d of %d base64 characters staged: resume after a reboot'
                  % (sent, len(b64)), file=sys.stderr)
            return 4
        if rc != 0:
            got = staged(p, tmp)
            if got > len(b64) or got < 0:
                print('staged length went wrong (%d, want %d): start over' % (got, len(b64)), file=sys.stderr)
                return 5
            if got <= sent:
                print('nothing of the group at %d landed (staged %d): the pipe is not taking this size' % (sent, got),
                      file=sys.stderr)
                return 7
            print('staged %d of %d: the group dropped bytes, continuing from the staged length' % (got, asked),
                  file=sys.stderr)
            sent = got - got % 4
            continue
        sent = asked

    if p.status('base64 -D -i %s -o %s.out' % (tmp, tmp), 60) != 0:   # BSD base64: -i/-o, no positional input
        print('the staged file did not decode', file=sys.stderr)
        return 6
    if p.status('shasum -a 256 %s.out | grep -c ^%s' % (tmp, want), 60) != 0:
        print('the copy hashed wrong; %s.out is left for inspection' % tmp, file=sys.stderr)
        return 6
    rc = p.status('mv %s.out %s && chmod %s %s && rm -f %s' % (tmp, args.dest, args.mode, args.dest, tmp), 30)
    print('pushed %s (%d bytes, sha %s) to %s in %d s' %
          (args.file, len(raw), want[:12], args.dest, int(time.monotonic() - began)))
    return 0 if rc == 0 else 1


if __name__ == '__main__':
    sys.exit(main())
