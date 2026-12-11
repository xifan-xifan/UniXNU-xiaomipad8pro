#!/usr/bin/env python3
"""Run one root command in native macOS over PianoDwc3's USB user pipe (the ACM function that carries a root zsh).

The Mac's end of the same link is tooling/native/usb-console.py, which needs fcntl and ioreg; this is the Windows end, found
by pyserial (the three ACM functions of the gadget are the kernel console, this pipe, and the HID input port). The command
is written verbatim, and its output is read up to a completion marker, so the exit status comes back too.

  win-user-pipe.py [--port COM6] [--timeout 60] COMMAND
  win-user-pipe.py --stdin-file FILE       (the command's text, for a secret or a long script: nothing is echoed)
"""
import argparse, os, re, serial, sys, time

MARK = re.compile(rb"__PIANOPIPE_(\d+)__(\d+)")


def pause_path():
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    return os.path.join(root, 'logs', 'usb-console', '.busy')


def process_alive(pid):
    """Is that pid still a process? A marker naming a dead one is not a holder of the ports."""
    if pid <= 0:
        return False
    if sys.platform == 'win32':
        import ctypes
        kernel32 = ctypes.windll.kernel32
        handle = kernel32.OpenProcess(0x1000, False, pid)      # PROCESS_QUERY_LIMITED_INFORMATION
        if not handle:
            return False
        kernel32.CloseHandle(handle)
        return True
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    except OSError:
        return False
    return True


def yield_marker():
    """Ask whoever holds the ACM ports to hand them over, and return the marker path if we made it.

    capture-com.ps1 -Resident holds COM5/COM6 for the whole unattended round and stands down only while
    logs/usb-console/.busy exists - the handshake piano-console.ps1, piano-shell.ps1 and board-address.ps1 already make.
    find-tablet.py reached this pipe with no handshake at all, so a cold round started while the resident capture was alive
    read "nothing answered the root pipe or the subnet" on a board answering that very pipe (2026-12-12 06:36,
    ul242-cold1). Its successor then hit the other half: the marker left by the previous round's capture (Stop-Process gives
    a PowerShell capture no chance to take it down) names a dead pid, the resident capture keeps the ports by its own
    staleness rule, and ul242-cold2 stopped 2 minutes in on the same message (06:46:49). So a marker that names a dead pid
    is cleared here, and a live one is waited out instead of being raced.
    """
    path = pause_path()
    if os.path.exists(path):
        try:
            first = open(path, encoding='utf-8', errors='replace').readline()
        except OSError:
            first = ''
        m = re.match(r'\s*(\d+)\b', first)
        if m and not process_alive(int(m.group(1))):
            try:
                os.remove(path)
                print('marker: cleared %s left by the dead pid %s' % (path, m.group(1)), file=sys.stderr)
            except OSError:
                pass
            time.sleep(1.5)
            return None
        for _ in range(8):          # a live holder: give it the beat its own docs promise
            if not os.path.exists(path):
                break
            time.sleep(1.0)
        return None
    try:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        open(path, 'w').close()
    except OSError:
        return None
    time.sleep(1.5)                 # the capture polls the marker and hands the ports back within a second
    return path


def open_port(port, tries=9):
    """Open the pipe, giving a standing-down capture the beat it needs; a single attempt races it."""
    last = None
    for _ in range(tries):
        try:
            return serial.Serial(port, 115200, timeout=0.5)
        except Exception as exc:     # PermissionError on a held port, SerialException on a vanishing one
            last = exc
            time.sleep(1.0)
    raise last


def main():
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument('--port', default='COM6')
    a.add_argument('--timeout', type=float, default=60.0)
    a.add_argument('--stdin-file', help='read the command from this file instead of argv')
    a.add_argument('command', nargs='?', default='')
    args = a.parse_args()
    command = open(args.stdin_file, encoding='utf-8').read() if args.stdin_file else args.command
    if not command.strip():
        print('nothing to run', file=sys.stderr)
        return 2
    token = int(time.time())
    marker = yield_marker()
    try:
        s = open_port(args.port)
    except Exception as exc:
        if marker:
            os.remove(marker)
        print('cannot open %s: %s' % (args.port, exc), file=sys.stderr)
        return 1
    body = command.rstrip('\n') + '\n' + f'printf "__PIANOPIPE_{token}__%d\\n" $?\n'
    s.write(body.encode())
    buf, deadline, status = b'', time.monotonic() + args.timeout, None
    while time.monotonic() < deadline:
        buf += s.read(65536)
        m = MARK.search(buf)
        if m and int(m.group(1)) == token:
            status = int(m.group(2))
            break
    out = buf.split(f'__PIANOPIPE_{token}__'.encode(), 1)[0]
    lines = out.decode('utf-8', 'replace').replace('\r\n', '\n').split('\n')
    sent = body.rstrip('\n').split('\n')
    while lines and any(lines[0].startswith(x[:40]) or x[:40].startswith(lines[0][:40]) for x in sent[:1]):
        lines.pop(0)
    print('\n'.join(lines).strip())
    s.close()
    if marker:
        os.remove(marker)
    return status if status is not None else (print('no completion marker within the timeout', file=sys.stderr) or 124)


if __name__ == '__main__':
    sys.exit(main())
