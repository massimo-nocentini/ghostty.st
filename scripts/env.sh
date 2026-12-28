# Sourced by the other scripts. Downloads and builds go to $GHOSTTY_BUILD.
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
B=${GHOSTTY_BUILD:-$ROOT/build}
# The VM: $VMDIR, else the LLVM-IR build of a pharo-vm working copy next to
# this one, else the stock VM that fetch.sh downloads.
if [ -z "$VMDIR" ]; then
  VMDIR=$ROOT/../pharo-vm/build/stack-llvm-jit-aot/build/vm
  [ -x "$VMDIR/pharo" ] || VMDIR=$B/vm/lib
fi
VM=$VMDIR/pharo
# Sets up the environment of the VM. VMs built without the third-party
# libraries find SDL2, cairo, FreeType... in deps-lib; the stock VM finds its
# own core library only through the path.
vm_environment() {
  export GHOSTTY_PHARO_HELPER=$ROOT/helper
  export LD_LIBRARY_PATH=$VMDIR:$B/deps-lib:$B/ghostty-vt/lib
}
# Keeps settings and caches of the builds and tests out of the user's home.
private_home() { mkdir -p "$B/home"; export HOME=$B/home; }
