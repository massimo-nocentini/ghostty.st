#!/bin/bash
# test.sh [script.st] - the SUnit suite, headless. With scripts/st/perf.st:
# speed, and a stress run of 20 s.
. "$(dirname "$0")/env.sh"; SCRIPT=$(realpath "${1:-$ROOT/scripts/st/test.st}"); vm_environment; need_plugin; private_home; cd "$B/image"
exec timeout 240 "$VM" --headless Ghostty.image --no-default-preferences st --quit "$SCRIPT"
