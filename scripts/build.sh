#!/bin/bash
# build.sh - libghostty-vt, then the C helper and its smoke test.
set -e; . "$(dirname "$0")/env.sh"; private_home
if [ ! -f "$B/ghostty-vt/lib/libghostty-vt.so" ]; then
  export ZIG_GLOBAL_CACHE_DIR=$B/cache/zig-global ZIG_LOCAL_CACHE_DIR=$B/cache/zig-local
  (cd "$B/ghostty" && "$B/zig/zig" build -Demit-lib-vt -Doptimize=ReleaseFast --prefix "$B/ghostty-vt")
fi
GHOSTTY_VT=$B/ghostty-vt "$ROOT/helper/build.sh"
