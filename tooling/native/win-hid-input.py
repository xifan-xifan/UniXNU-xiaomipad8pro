#!/usr/bin/env python3
"""Keyboard and mouse input into native macOS from Windows, over PianoDwc3's input port (COM7 by default).

The Mac's end is tooling/native/piano-input.py, which opens the port through usb-console.py and needs fcntl, ioreg and
select; this is the Windows end of the same protocol (package/PianoDwc3/HidInput.h). The command grammar, the US layout,
the key names and the report builders are imported from piano-input.py, so both ends speak from one table.

  win-hid-input.py status | release | keys
  win-hid-input.py type --stdin [--enter]        the text on stdin (a password: not in argv, history or ps)
  win-hid-input.py key return | tab | cmd+space | shift ... [--repeat N]
  win-hid-input.py move DX DY [--steps N] | click [left|right|middle] [--double] | scroll DY [DX] | drag DX DY
  win-hid-input.py raw "K 0 4"                   one protocol line as it goes on the wire

Typed text is never printed, logged or written anywhere: only the tablet's counts come back.
"""
import argparse
import importlib.util
import sys
import time
from pathlib import Path

import serial

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('piano_input', HERE / 'piano-input.py')
pi = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pi)


class WinPort:
    """The duck type piano-input.py's run() expects: send a line, read the one line that answers it."""

    def __init__(self, port, delay=8.0, ack=True):
        self.serial = serial.Serial(port, 115200, timeout=0.2)
        self.serial.reset_input_buffer()
        self.delay, self.ack, self.buffer = delay / 1000.0, ack, b''

    def reply(self, timeout=1.5):
        deadline = time.monotonic() + timeout
        while b'\n' not in self.buffer:
            if time.monotonic() >= deadline:
                return None
            self.buffer += self.serial.read(self.serial.in_waiting or 1)
        line, self.buffer = self.buffer.split(b'\n', 1)
        return line.decode(errors='replace').strip()

    def send(self, line):
        self.serial.write(line.encode() + b'\n')
        answer = self.reply() if self.ack else 'ok'
        if answer is None:
            raise pi.InputError(f'no answer from the tablet within 1.5 s ({self.serial.port}; piano-usb-hid=1? --no-ack sends blind)')
        if answer.startswith('err'):
            raise pi.InputError(f'the tablet refused a command: {answer}')
        if self.delay:
            time.sleep(self.delay)
        return answer

    def close(self):
        self.serial.close()


def main(argv=None):
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument('--port', default='COM7', help="the input ACM function (the gadget's third: COM5 console, COM6 pipe, COM7 input)")
    a.add_argument('--no-ack', action='store_true', help='do not wait for the tablet answers')
    a.add_argument('--delay', type=float, default=8, help='milliseconds between reports (default 8)')
    c = a.add_subparsers(dest='command', required=True)
    t = c.add_parser('type')
    t.add_argument('text', nargs='?')
    t.add_argument('--stdin', action='store_true', help='read the text from stdin')
    t.add_argument('--enter', action='store_true', help='press Return afterwards')
    k = c.add_parser('key')
    k.add_argument('name')
    k.add_argument('--repeat', type=int, default=1)
    m = c.add_parser('move')
    m.add_argument('dx', type=int)
    m.add_argument('dy', type=int)
    m.add_argument('--steps', type=int, default=1)
    cl = c.add_parser('click')
    cl.add_argument('button', nargs='?', default='left')
    cl.add_argument('--double', action='store_true')
    sc = c.add_parser('scroll')
    sc.add_argument('dy', type=int)
    sc.add_argument('dx', type=int, nargs='?', default=0)
    dr = c.add_parser('drag')
    dr.add_argument('dx', type=int)
    dr.add_argument('dy', type=int)
    dr.add_argument('--steps', type=int, default=10)
    c.add_parser('release')
    c.add_parser('status')
    c.add_parser('keys')
    r = c.add_parser('raw')
    r.add_argument('line')
    args = a.parse_args(argv)

    port = WinPort(args.port, args.delay, not args.no_ack)
    try:
        if args.command == 'type':
            text = sys.stdin.read().rstrip('\n') if args.stdin else args.text
            if not text:
                print('nothing to type', file=sys.stderr)
                return 2
            lines = pi.text_lines(text)
            if args.enter:
                lines += pi.key_lines('return')
        elif args.command == 'key':
            lines = pi.key_lines(args.name) * max(1, args.repeat)
        elif args.command == 'move':
            lines = pi.move_lines(args.dx, args.dy, args.steps)
        elif args.command == 'click':
            lines = pi.click_lines(args.button, args.double)
        elif args.command == 'scroll':
            lines = pi.scroll_lines(args.dy, args.dx)
        elif args.command == 'drag':
            lines = pi.drag_lines(args.dx, args.dy, args.steps)
        elif args.command == 'release':
            lines = ['R']
        elif args.command == 'status':
            print(port.send('?'))
            return 0
        elif args.command == 'keys':
            print(' '.join(sorted(pi.US)))
            return 0
        else:
            lines = [args.line]
        last = ''
        for line in lines:
            last = port.send(line)
        print(f'sent {len(lines)} report(s), the tablet said: {last}')
        return 0
    finally:
        port.close()


if __name__ == '__main__':
    sys.exit(main())
