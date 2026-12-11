#!/usr/bin/env python3
"""Find the tablet's root SSH address, Wi-Fi first and the USB link as the fallback.

Prints one IPv4 address on stdout, or nothing when the tablet is not reachable.

Order: the address a caller already knows (--prior), then a LAN scan of the router's subnet, then the USB gadget - first from
this machine's own neighbour table, then by asking the board through the root pipe. The gadget matters because a network can
join and still not carry a session: on 2026-12-08 the unit associated (en0 192.168.31.98, gateway answered, https 200) and the
access point refused to bridge it to this machine, so the scan saw an empty subnet while ssh over the USB link was fine.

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

GADGET_MAC = "02-50-49-41-4E"      # the gadget's own MAC prefix (ASCII "PIAN"), the same on every boot and every unit


def open_port(ip, port, timeout):
    sock = socket.socket()
    sock.settimeout(timeout)
    try:
        return sock.connect_ex((ip, port)) == 0
    finally:
        sock.close()


def neighbor_address():
    """The link-local address this machine already holds for the gadget, with nothing asked of the board.

    The board self-assigns a fresh 169.254 address per boot, so a round cannot carry the last one over, and the board's ARP
    announcement is the only thing that tells us the new one. Windows caches that announcement, and the MAC is fixed, so the
    entry is findable here: ul242-cold2 lost its address to the root pipe's port handshake at 06:46:49 while the address sat
    in this table the whole time.
    """
    if os.name != "nt":
        return ""
    cmd = ["powershell", "-NoProfile", "-Command",
           "Get-NetNeighbor -IPAddress 169.254.* | Where-Object { $_.LinkLayerAddress -like '"
           + GADGET_MAC + "-*' } | ForEach-Object { $_.IPAddress }"]
    try:
        out = subprocess.run(cmd, capture_output=True, text=True, timeout=20)
    except (subprocess.TimeoutExpired, OSError):
        return ""
    for line in (out.stdout or "").split():
        if re.fullmatch(r"\d{1,3}(?:\.\d{1,3}){3}", line):
            return line
    return ""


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
    ap.add_argument("--no-pipe", action="store_true", help="never ask the root pipe (LAN and neighbour table only)")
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

    candidates = [a for a in [neighbor_address()] + ([] if args.no_pipe else [usb_address(args.pipe, args.pipe_timeout)]) if a]
    for addr in candidates:
        if open_port(addr, args.port, 2.0):
            print(addr)
            return 0
    if candidates:
        print("seen but not answering on %d: %s" % (args.port, " ".join(candidates)), file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main())
