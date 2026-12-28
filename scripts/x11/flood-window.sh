#!/bin/bash
# flood-window.sh [floods] - typing in one window while terminals flood, 1 to 4
# of them (default 1), on the private X server ($DISPLAY, else :97), which must
# run. SIZE=200x60 or SIZE=full: large terminals, for start-x.sh 97 1920x1200.
# SHOT=out.png takes a screenshot.
. "$(dirname "$0")/../env.sh"; private_home
export DISPLAY=${DISPLAY:-:97} FLOODS=${1:-1} XDO=$ROOT/scripts/x11/xdo.sh
exec "$ROOT/scripts/run.sh" "$ROOT/scripts/st/flood-window.st"
