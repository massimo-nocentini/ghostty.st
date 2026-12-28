#!/bin/bash
# fetch.sh - downloads the pinned Zig, ghostty sources, Pharo 15 image and
# stock VM (for its libraries) into build/. What is already there is kept.
set -e; . "$(dirname "$0")/env.sh"
ZIG=zig-x86_64-linux-0.17.1
GHOSTTY_TAG=vt-1.1.0 GHOSTTY_COMMIT=58deb5fb92503433c9da25047f9e7932b0ef1a2c
IMAGE=Pharo15.0-SNAPSHOT.build.355.sha.955e896ea8.arch.64bit.zip
STOCK_VM=PharoVM-v12.0.8-beta+0.58b42c9-Linux-x86_64-bin.zip

mkdir -p "$B/dl"
get() { # URL SHA256 FILE
  [ -f "$B/dl/$3" ] || curl -fsSL "$1" -o "$B/dl/$3"
  echo "$2  $B/dl/$3" | sha256sum -c --quiet
}
get https://ziglang.org/download/0.17.1/$ZIG.tar.xz \
  3581863e3cbcfd0fce0efc682ce7e9e93da96668a977791d356a26d2a7e9b17a $ZIG.tar.xz
get https://files.pharo.org/image/150/$IMAGE \
  3fbc839823d0ef8e7b741500021a179470ec33c9cd675cc050003dfcf9e10899 $IMAGE
get https://files.pharo.org/vm/pharo-spur64-headless/Linux-x86_64/${STOCK_VM/+/%2B} \
  b59c618e04d533aa21f10d96d40b2c88674a122fb609c12d65f4bb3fed640f41 $STOCK_VM

[ -x "$B/zig/zig" ] || { mkdir -p "$B/zig"; tar -xJf "$B/dl/$ZIG.tar.xz" -C "$B/zig" --strip-components=1; }
[ -d "$B/vm" ] || unzip -q "$B/dl/$STOCK_VM" -d "$B/vm"
if [ ! -d "$B/deps-lib" ]; then
  mkdir "$B/deps-lib"
  for name in SDL2 cairo.so freetype fontconfig png pixman expat harfbuzz bz2 git2 ssh2 ssl crypto; do
    cp -a "$B"/vm/lib/lib$name* "$B/deps-lib/"
  done
fi
if [ ! -d "$B/image" ]; then
  rm -rf "$B/image.new"; mkdir "$B/image.new"; unzip -q "$B/dl/$IMAGE" -d "$B/image.new"
  mv "$B"/image.new/*.image "$B/image.new/Pharo15.image"
  mv "$B"/image.new/*.changes "$B/image.new/Pharo15.changes"
  mv "$B/image.new" "$B/image"
fi
[ -d "$B/ghostty" ] || git clone -q -c advice.detachedHead=false --depth 1 --branch $GHOSTTY_TAG https://github.com/ghostty-org/ghostty.git "$B/ghostty"
[ "$(git -C "$B/ghostty" rev-parse HEAD)" = $GHOSTTY_COMMIT ] || { echo "ghostty is not at $GHOSTTY_COMMIT" >&2; exit 1; }
echo "fetched into $B"
