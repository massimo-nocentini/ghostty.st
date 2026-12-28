# ghostty.st

A terminal in the Pharo world: [libghostty-vt](https://github.com/ghostty-org/ghostty) 1.1.0 (its C ABI) interprets the
output of the program, cairo paints it, and a Morphic widget takes the keys and the mouse.

For Pharo 15 on a VM with the **GhosttyPlugin**, which holds libghostty-vt, starts the programs and moves the bytes
(`docs/Ghostty.md` of `massimo-nocentini/pharo-vm`). Tested on Linux x86_64.

```
program <- PTY <-> GhosttyPlugin (libghostty-vt) <- GhosttyVTSession: pump, wait for the semaphore
                         |
                         +-> the rows that changed -> WordArray -> GhosttyVTPainter (cairo) -> GhosttyVTMorph
```

## Use

```smalltalk
GhosttyVTMorph open.                                "$SHELL"
GhosttyVTMorph openOn: #( '/usr/bin/htop' ).        "a program and its arguments"
```

or, in the world menu, Tools > Terminal (Ghostty). Shift-PageUp and Shift-PageDown scroll back, Ctrl-Shift-V pastes;
every other key goes to the program.

Without the widget, `GhosttyVTTerminal` is a terminal to feed bytes to, and `GhosttyVTSession` a program running in one.
What goes wrong is a `GhosttyVTError`: a program that cannot be started, with the reason, or `GhosttyVTUnavailable` when
the VM has no plugin (`GhosttyVTPrimitives isAvailable`).

## Build

The VM: `pharo-vm`, configured with `-DFEATURE_PLUGIN_GHOSTTY=ON`. Then

```smalltalk
Metacello new baseline: 'GhosttyVT'; repository: 'tonel:///path/to/ghostty.st/src'; load.
```

in an image on that VM, which must find cairo and SDL2. Or with the scripts:

```
scripts/fetch.sh             # pinned downloads into build/: Pharo 15, and SDL2, cairo... out of the stock VM
scripts/build-image.sh       # build/image/Ghostty.image
scripts/test.sh              # the SUnit suite, headless
scripts/test.sh scripts/st/perf.st
scripts/run.sh               # a window with a terminal
```

They run the VM in `$VMDIR`, else the one of a `pharo-vm` working copy next to this one
(`build/stack-llvm-jit-aot/build/vm`).

`scripts/x11` has a private X server with xdotool, to try the widget on a machine without a display;
`scripts/x11/flood-window.sh` types in one window while programs flood terminals in others.

## What is where

| | |
|---|---|
| `src/GhosttyVT-Core` | `GhosttyVTPrimitives` (the plugin's primitives), `GhosttyVTTerminal`, `GhosttyVTPty`, `GhosttyVTSession` |
| `src/GhosttyVT-Morphic` | `GhosttyVTMorph`, `GhosttyVTPainter`, `GhosttyVTKeyMap` |
| `src/GhosttyVT-Tests` | terminal, real programs (bash, vim, htop), programs that flood the terminal, widget pixels |

## A program that never stops printing

`yes`, `cat /dev/urandom` or worse does not freeze the image. One call of the plugin works for 3 ms and at most one step of
the terminal more. All sessions pump one after the other, and when they have worked for 3 ms together the image gets as
long for its other processes, unless it is idle (`GhosttyVTSession class>>#turn:`). Painting rests in the same way
(`GhosttyVTMorph class>>#paintSoon:`). `GhosttyVTFloodTest` measures it.

The user interrupt (Cmd-.) and errors stop one terminal, not the others: no session holds a lock that another process, such
as the user interface, waits for (`GhosttyVTSession class>>#uninterrupted:`). While a program floods, the interrupt usually
finds the process of that session.

What can still wait without a bound is the start of a program that is, or whose home directory is, on a network file system
that does not answer.

## Known limits

- No selection or copy with the mouse, no images, no blinking cursor.
- One font (DejaVu Sans Mono) without fallback: it has no CJK characters.
- A terminal has 131072 cells at most: in a window that is larger some rows stay empty.
- A session that is dropped without `close` lives until the VM ends.
- Each running program takes one of the VM's external semaphores, 256 by default (`Smalltalk vm maxExternalSemaphores:`).
- A user interrupt that finds the user interface process while it draws can freeze Pharo 15, also without any terminal: its
  `OSSDL2FormRenderer>>updateAreas:immediate:` holds a lock then, which the next user interface process waits for.
- Linux only for now. The VM's plugin also compiles for macOS, untried.

## License

MIT. libghostty-vt is MIT too, by Mitchell Hashimoto and the Ghostty contributors; it is in the plugin, not in this repository.
