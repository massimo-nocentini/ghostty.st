#!/bin/bash
# start-x.sh [display] [size] - the private X server, in the foreground
# (default: 97 1280x900).
. "$(dirname "$0")/../env.sh"; cd "$B/x11"
LD_LIBRARY_PATH=$B/x11/root/usr/lib/x86_64-linux-gnu exec ./Xvfb :${1:-97} -screen 0 ${2:-1280x900}x24 -nolisten tcp -xkbdir "$B/x11/root/usr/share/X11/xkb"
