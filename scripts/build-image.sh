#!/bin/bash
# build-image.sh - Pharo 15 with the packages of src/ -> build/image/Ghostty.image
set -e; . "$(dirname "$0")/env.sh"; vm_environment; private_home; cd "$B/image"
export GHOSTTY_ST=$ROOT/src
rm -f Ghostty.image Ghostty.changes
timeout 300 "$VM" --headless Pharo15.image --no-default-preferences save Ghostty > /dev/null
timeout 300 "$VM" --headless Ghostty.image --no-default-preferences st --save --quit "$ROOT/scripts/st/load.st" > load.log 2>&1 && grep -q '^LOADED' load.log \
  || { cat load.log; exit 1; }
echo "$B/image/Ghostty.image"
