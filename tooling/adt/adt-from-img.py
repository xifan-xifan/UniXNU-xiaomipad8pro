import sys
from pathlib import Path
sys.path.insert(0, 'tooling/persist')
import common

img, want, out = Path(sys.argv[1]), sys.argv[2], sys.argv[3]
data = img.read_bytes()
off = None
for i in range(0, len(data) - 512, 512):
    if data[i + 82:i + 88] == b'FAT32 ' and data[i + 510:i + 512] == b'\x55\xaa':
        off = i
        break
if off is None:
    print('no FAT32 boot sector found')
    sys.exit(2)
r = common.fat32_read(data[off:])
names = [n for n in r['files'] if want in n]
print('offset', off, 'files', len(r['files']), 'problems', r['problems'][:2], 'match', names)
if not names:
    sys.exit(3)
Path(out).write_bytes(r['files'][names[0]])
print('wrote', out, len(r['files'][names[0]]), 'bytes')
