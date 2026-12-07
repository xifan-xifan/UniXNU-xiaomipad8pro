#!/usr/bin/env python3
"""Push one file to the tablet's native macOS over PianoDwc3's USB user pipe (Windows end).

The pipe is a root zsh on an ACM function, so the file goes as base64 in fixed chunks appended with printf, and the copy is
checked by sha-256 before it is renamed into place. The Mac end of the same link is tooling/native/usb-console.py; this is the
Windows end, which needs neither fcntl nor ioreg.

  win-push-file.py [--port COM6] [--chunk 2048] [--mode 755] [--retries 3] FILE DEST
"""
import argparse, base64, hashlib, re, serial, sys, time

MARK = re.compile(rb"__PIANOPIPE_(\d+)__(\d+)")


def run(s, token, command, timeout):
    body = command.rstrip('\n') + '\n' + 'printf "__PIANOPIPE_%d__%%d\\n" $?\n' % token
    s.write(body.encode())
    buf, deadline = b'', time.monotonic() + timeout
    while time.monotonic() < deadline:
        buf += s.read(65536)
        m = MARK.search(buf)
        if m and int(m.group(1)) == token:
            return int(m.group(2)), buf.split(('__PIANOPIPE_%d__' % token).encode(), 1)[0]
    return None, buf


def main():
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument('--port', default='COM6')
    a.add_argument('--chunk', type=int, default=2048)
    a.add_argument('--mode', default='755')
    a.add_argument('--retries', type=int, default=3)
    a.add_argument('file')
    a.add_argument('dest')
    args = a.parse_args()
    raw = open(args.file, 'rb').read()
    want = hashlib.sha256(raw).hexdigest()
    b64 = base64.b64encode(raw).decode()
    tmp = '/var/tmp/win-push-%d.b64' % int(time.time())
    for attempt in range(1, args.retries + 1):
        with serial.Serial(args.port, 115200, timeout=0.5) as s:
            token = int(time.time())
            s.reset_input_buffer()
            run(s, token, 'rm -f %s' % tmp, 20)
            ok = True
            for i in range(0, len(b64), args.chunk):
                rc, _ = run(s, token, "printf '%%s' '%s' >> %s" % (b64[i:i + args.chunk], tmp), 30)
                if rc != 0:
                    print('chunk at %d refused (rc=%s)' % (i, rc), file=sys.stderr)
                    ok = False
                    break
                time.sleep(0.08)
            if not ok:
                continue
            rc, out = run(s, token, 'base64 -D %s > %s.out && shasum -a 256 %s.out' % (tmp, tmp, tmp), 60)
            got = out.decode('utf-8', 'replace').strip().split()
            if rc != 0 or not got or got[0] != want:
                print('attempt %d: sha mismatch, got %s want %s' % (attempt, got[:1], want[:12]), file=sys.stderr)
                continue
            rc, _ = run(s, token, 'mv %s.out %s && chmod %s %s && rm -f %s && ls -l %s' %
                        (tmp, args.dest, args.mode, args.dest, tmp, args.dest), 30)
            print('pushed %s (%d bytes, sha %s) to %s rc=%s' % (args.file, len(raw), want[:12], args.dest, rc))
            return 0 if rc == 0 else 1
    print('gave up after %d attempts' % args.retries, file=sys.stderr)
    return 1


if __name__ == '__main__':
    sys.exit(main())
