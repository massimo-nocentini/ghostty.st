#!/bin/bash
# xdo.sh ... - xdotool on the private X server ($DISPLAY, else :97).
. "$(dirname "$0")/../env.sh"
DISPLAY=${DISPLAY:-:97} LD_LIBRARY_PATH=$B/x11/root/usr/lib/x86_64-linux-gnu exec "$B/x11/root/usr/bin/xdotool" "$@"
