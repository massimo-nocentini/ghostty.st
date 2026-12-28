# Sourced by the other scripts. Downloads and builds go to $GHOSTTY_BUILD.
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
B=${GHOSTTY_BUILD:-$ROOT/build}
# The VM, with its GhosttyPlugin: $VMDIR, else the LLVM-IR build of a pharo-vm
# working copy next to this one.
VMDIR=${VMDIR:-$ROOT/../pharo-vm/build/stack-llvm-jit-aot/build/vm}
VM=$VMDIR/pharo
# Sets up the environment of the VM. VMs built without the third-party
# libraries find SDL2, cairo, FreeType... in deps-lib.
vm_environment() {
  [ -x "$VM" ] || { echo "No VM in $VMDIR: set VMDIR" >&2; exit 1; }
  export LD_LIBRARY_PATH=$VMDIR:$B/deps-lib
}
need_plugin() {
  [ -f "$VMDIR/libGhosttyPlugin.so" ] || [ -f "$VMDIR/libGhosttyPlugin.dylib" ] || {
    echo "The VM in $VMDIR has no GhosttyPlugin: build it with -DFEATURE_PLUGIN_GHOSTTY=ON, or set VMDIR" >&2; exit 1; }
}
# Keeps settings and caches of the builds and tests out of the user's home.
private_home() { mkdir -p "$B/home"; export HOME=$B/home; }
