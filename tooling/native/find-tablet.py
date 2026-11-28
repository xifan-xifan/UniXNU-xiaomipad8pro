#!/usr/bin/env python3
"""Find the tablet on the LAN by its root SSH port.

Prints one IPv4 address on stdout, or nothing when the tablet is not reachable.
The USB NCM link freezes in the device-to-host direction, so the Wi-Fi association
is the route that actually works; the address comes from the router and can change.

    python tooling/native/find-tablet.py [--subnet 192.168.31] [--port 2222] [--prior 192.168.31.98]
"""
import argparse
import concurrent.futures as cf
import socket
import sys


def open_port(ip, port, timeout):
    sock = socket.socket()
    sock.settimeout(timeout)
    try:
        return sock.connect_ex((ip, port)) == 0
    finally:
        sock.close()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--subnet", default="192.168.31")
    ap.add_argument("--port", type=int, default=2222)
    ap.add_argument("--prior", default="", help="try this full address first")
    ap.add_argument("--timeout", type=float, default=0.35)
    ap.add_argument("--workers", type=int, default=64)
    ap.add_argument("--all", action="store_true", help="print every host with the port open")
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

    for ip in [args.prior] + found if args.all else found[:1]:
        if ip:
            print(ip)
    return 0 if found or args.prior else 1


if __name__ == "__main__":
    sys.exit(main())
