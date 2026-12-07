#!/usr/bin/env python3
"""Find the tablet's root SSH address, Wi-Fi first and the USB link as the fallback.

Prints one IPv4 address on stdout, or nothing when the tablet is not reachable.

Order: the address a caller already knows (--prior), then a LAN scan of the router's subnet, then the USB
gadget. The last one matters because a network can join and still not carry a session: on 2026-12-08 the
unit associated (en0 192.168.31.98, gateway answered, https 200) and the access point refused to bridge it
to this machine, so the scan saw an empty subnet while ssh over the USB link was fine. The USB address is
link-local and read from the board itself through the root pipe, so it is right whatever the last boot chose.

    python tooling/native/find-tablet.py [--subnet 192.168.31] [--port 2222] [--prior 192.168.31.98]
                                         [--pipe COM6] [--no-pipe]
"""
import argparse
import concurrent.futures as cf
import os
import re
import subprocess
import socket
import sys


def open_port(ip, port, timeout):
    sock = socket.socket()
    sock.settimeout(timeout)
    try:
        return sock.connect_ex((ip, port)) == 0
    finally:
        sock.close()


def usb_address(port, timeout):
    """Ask the board itself for the address on its USB interface, through the root pipe."""
    helper = os.path.join(os.path.dirname(os.path.abspath(__file__)), "win-user-pipe.py")
    if not os.path.exists(helper):
        return ""
    try:
        out = subprocess.run([sys.executable, helper, "--port", port, "--timeout", str(int(timeout)),
                              "ifconfig en1 | grep inet"],
                             capture_output=True, text=True, timeout=timeout + 15)
    except (subprocess.TimeoutExpired, OSError):
        return ""
    match = re.search(r"inet (\d{1,3}(?:\.\d{1,3}){3})", out.stdout or "")
    return match.group(1) if match else ""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--subnet", default="192.168.31")
    ap.add_argument("--port", type=int, default=2222)
    ap.add_argument("--prior", default="", help="try this full address first")
    ap.add_argument("--timeout", type=float, default=0.35)
    ap.add_argument("--workers", type=int, default=64)
    ap.add_argument("--all", action="store_true", help="print every host with the port open")
    ap.add_argument("--pipe", default="COM6", help="serial port of the root pipe, for the USB fallback")
    ap.add_argument("--pipe-timeout", type=float, default=20.0)
    ap.add_argument("--no-pipe", action="store_true", help="never ask the root pipe (LAN only)")
    args = ap.parse_args()

    if args.prior and open_port(args.prior, args.port, args.timeout):
        if not args.all:
            print(args.prior)
            return 0

    hosts = ["%s.%d" % (args.subnet, i) for i in range(1, 255)]
    found = []
    with cf.ThreadPoolExecutor(max_workers=args.workers) as pool:
        for ip, ok in zip(hosts, pool.map(lambda h: open_port(h, args.port, args.timeout), hosts)):
            if ok and ip != args.prior:
                found.append(ip)

    if args.all:
        for ip in [args.prior] + found:
            if ip:
                print(ip)
        return 0 if found or args.prior else 1

    if found:
        print(found[0])
        return 0

    if not args.no_pipe:
        addr = usb_address(args.pipe, args.pipe_timeout)
        if addr and open_port(addr, args.port, 2.0):
            print(addr)
            return 0
    return 1


if __name__ == "__main__":
    sys.exit(main())