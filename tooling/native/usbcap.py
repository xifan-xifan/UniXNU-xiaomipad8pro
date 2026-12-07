import sys, time
from pathlib import Path
import serial
from serial.tools import list_ports

out = Path(sys.argv[1]); limit = float(sys.argv[2])
deadline = time.time() + limit
f = out.open("wb")
seen = set(); total = 0
while time.time() < deadline:
    ports = [p for p in list_ports.comports() if p.hwid and "VID:PID=1209:0001" in p.hwid.upper()]
    if not ports:
        time.sleep(0.25); continue
    p = ports[0]
    if p.device in seen:
        time.sleep(0.2); continue
    seen.add(p.device)
    try:
        with serial.Serial(p.device, 115200, timeout=0.3) as s:
            while time.time() < deadline:
                data = s.read(4096)
                if data:
                    f.write(data); f.flush(); total += len(data)
    except Exception as e:
        print("port", p.device, "error", e, flush=True)
        seen.discard(p.device)
        time.sleep(0.5)
f.close()
print("captured", total, "bytes; ports", sorted(seen), flush=True)
