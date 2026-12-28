#!/bin/bash
# setup.sh - Xvfb, xdotool and xwd in build/x11, from unpacked Ubuntu packages:
# no root and nothing installed. For looking at the widget without a display.
set -e; . "$(dirname "$0")/../env.sh"; X=$B/x11; mkdir -p "$X"/{debs,root,xkbbin}; cd "$X/debs"
apt-get download xvfb xkb-data x11-xkb-utils xdotool x11-apps libxdo3 libxtst6 libxinerama1 libxkbcommon0 \
  libxfont2 libfontenc1 libxkbfile1 libxmu6 libxt6t64 libxaw7 libxpm4 libsm6 libice6 libpixman-1-0 libunwind8 \
  libgl1 libglvnd0 libglx0 libglx-mesa0 libxcb-glx0 libxcb-shape0 libxshmfence1 libxext6 libxrender1 libxi6 \
  libxcursor1 libxrandr2 libxfixes3 libxss1 libxau6 libxdmcp6 libx11-6 libx11-xcb1 libxcb1 > /dev/null
for d in *.deb; do dpkg-deb -x "$d" ../root; done
# Xvfb runs /usr/bin/xkbcomp: point it to ./xkbbin, a path of the same length.
python3 -I - "$X" <<'P'
import sys
x = sys.argv[1]
b = open(x + '/root/usr/bin/Xvfb', 'rb').read()
assert b.count(b'\0/usr/bin\0') == 1
open(x + '/Xvfb', 'wb').write(b.replace(b'\0/usr/bin\0', b'\0./xkbbin\0'))
P
printf '#!/bin/sh\nexport LD_LIBRARY_PATH="%s"\nexec "%s" "$@"\n' "$X/root/usr/lib/x86_64-linux-gnu" "$X/root/usr/bin/xkbcomp" > "$X/xkbbin/xkbcomp"
chmod +x "$X/Xvfb" "$X/xkbbin/xkbcomp"; echo "$X"
