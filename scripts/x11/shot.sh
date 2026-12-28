#!/bin/bash
# shot.sh OUT.png - screenshot of the private X server (needs Python's Pillow).
set -e; . "$(dirname "$0")/../env.sh"
DISPLAY=${DISPLAY:-:97} LD_LIBRARY_PATH=$B/x11/root/usr/lib/x86_64-linux-gnu "$B/x11/root/usr/bin/xwd" -root -silent -out "$B/x11/shot.xwd"
python3 -I - "$B/x11/shot.xwd" "$1" <<'P'
import struct, sys
from PIL import Image
b = open(sys.argv[1], 'rb').read()
h = struct.unpack('>25I', b[:100])
data = b[h[0] + h[19] * 12:]
Image.frombytes('RGB', (h[4], h[5]), data, 'raw', {24: 'BGR', 32: 'BGRX'}[h[11]], h[12]).save(sys.argv[2])
P
