#!/bin/bash
# run.sh [script.st] - the image in a window on $DISPLAY, with a terminal.
. "$(dirname "$0")/env.sh"; SCRIPT=$(realpath "${1:-$ROOT/scripts/st/open.st}"); vm_environment; need_plugin; cd "$B/image"
exec "$VM" Ghostty.image --interactive --no-default-preferences st "$SCRIPT"
