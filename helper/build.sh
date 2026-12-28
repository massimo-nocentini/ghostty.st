#!/bin/sh
# Builds libghosttypharo.so and pgt-launch next to this script and runs the C
# smoke test under ASan and UBSan. GHOSTTY_VT is libghostty-vt's prefix.
set -e
H=$(cd "$(dirname "$0")" && pwd); V=$(cd "${GHOSTTY_VT:-$H/../build/ghostty-vt}" && pwd); CC=${CC:-cc}
$CC -std=c11 -O2 -g -Wall -Wextra -Werror -fPIC -fvisibility=hidden -shared -I"$V/include" "$H/pgt.c" -o "$H/libghosttypharo.so" \
  -L"$V/lib" -lghostty-vt -Wl,-z,defs -Wl,-rpath,"$V/lib" -Wl,-soname,libghosttypharo.so
$CC -std=c11 -O2 -Wall -Wextra -Werror "$H/pgt-launch.c" -o "$H/pgt-launch"
$CC -g -fsanitize=address,undefined -I"$V/include" "$H/pgt.c" "$H/smoke.c" -o "$H/smoke" -L"$V/lib" -lghostty-vt -Wl,-rpath,"$V/lib"
"$H/smoke"
