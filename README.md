# ghostty.st

A terminal in the Pharo world: [libghostty-vt](https://github.com/ghostty-org/ghostty) 1.1.0 (its C ABI) interprets the
output of the program, cairo paints it, and a Morphic widget takes the keys and the mouse.

A prototype, for Linux x86_64 and Pharo 15.

```
program <- pgt-launch <- tty_spawn (the VM's libtty) <- PTY
PTY -> GhosttyVTSession -> libghostty-vt -> pgt_frame -> WordArray -> GhosttyVTPainter (cairo) -> GhosttyVTMorph
```

## Use

```smalltalk
GhosttyVTMorph open.                                "$SHELL"
GhosttyVTMorph openOn: #( '/usr/bin/htop' ).        "a program and its arguments"
```

or, in the world menu, Tools > Terminal (Ghostty). Shift-PageUp and Shift-PageDown scroll back, Ctrl-Shift-V pastes;
every other key goes to the program.

Without the widget, `GhosttyVTTerminal` is a terminal to feed bytes to, and `GhosttyVTSession` a program running in one.

## Build

```
scripts/fetch.sh         # pinned downloads into build/: Zig 0.17.1, ghostty vt-1.1.0, Pharo 15, the stock VM
scripts/build.sh         # libghostty-vt, the C helper and its smoke test
scripts/build-image.sh   # build/image/Ghostty.image
scripts/test.sh          # the SUnit suite, headless
scripts/run.sh           # a window with a terminal
```

The scripts run the VM in `$VMDIR`, else the LLVM-IR VM of a `pharo-vm` working copy next to this one
(`build/stack-llvm-jit-aot/build/vm`), else the stock VM.

To load the code in another image, start it with `GHOSTTY_PHARO_HELPER` naming the directory that holds
`libghosttypharo.so` and `pgt-launch`, then

```smalltalk
Metacello new baseline: 'GhosttyVT'; repository: 'tonel:///path/to/ghostty.st/src'; load.
```

The VM must have `libtty.so` next to it, and cairo and SDL2 where uFFI finds them.

`scripts/x11` has a private X server with xdotool, to try the widget on a machine without a display.

## What is where

| | |
|---|---|
| `helper/pgt.c` | one FFI call per frame instead of several per cell; keys, mouse and paste; replies to the program are queued in C, so there are no callbacks |
| `helper/pgt-launch.c` | gives the program default signals and closes the VM's descriptors (see below) |
| `src/GhosttyVT-Core` | `GhosttyVTTerminal`, `GhosttyVTPty`, `GhosttyVTSession`, the FFI libraries |
| `src/GhosttyVT-Morphic` | `GhosttyVTMorph`, `GhosttyVTPainter`, `GhosttyVTKeyMap` |
| `src/GhosttyVT-Tests` | terminal, real programs (bash, vim, htop) and widget pixels |

## Known limits

- No selection or copy with the mouse, no images, no blinking cursor.
- One font (DejaVu Sans Mono) without fallback: it has no CJK characters.
- The PTY is polled, every 2 ms while there is output and every 20 ms when idle. The VM's LibUVPlugin could replace that.
- `tty_spawn` lets the program inherit the signals the VM ignores (SIGPIPE; also SIGINT when a script started the VM in
  the background, and then Ctrl-C does nothing) and its open files. `pgt-launch` undoes it.

## License

MIT. libghostty-vt is MIT too, by Mitchell Hashimoto and the Ghostty contributors; it is downloaded, not included.
