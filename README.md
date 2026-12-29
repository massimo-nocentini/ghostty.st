# ghostty.st

A terminal in the Pharo world: [libghostty-vt](https://github.com/ghostty-org/ghostty) 1.1.0 (its C ABI) interprets the
output of the program, cairo draws the letters, and a Morphic widget takes the keys and the mouse.

For Pharo 15 on a VM with the **GhosttyPlugin**, which holds libghostty-vt, starts the programs, moves the bytes and paints
the rows (`docs/Ghostty.md` of `massimo-nocentini/pharo-vm`). Nothing here calls a library by FFI. Tested on Linux, and on macOS with Apple silicon.

```
program <- PTY <-> GhosttyPlugin (libghostty-vt) <- GhosttyVTSession: pump, wait for the semaphore
                         |
                         +-> the rows that changed -> WordArray -> GhosttyVTPainter -> GhosttyPlugin (cairo)
                                                                                            |
                                                                       GhosttyVTMorph <- Form
```

## Use

```smalltalk
GhosttyVTMorph open.                                "$SHELL"
GhosttyVTMorph openOn: #( '/usr/bin/htop' ).        "a program and its arguments"
```

or, in the world menu, Library > Terminal (Ghostty). Shift-PageUp and Shift-PageDown scroll back, Ctrl-Shift-V pastes, and
Alt-., Ctrl-. and Cmd-. are Pharo's user interrupt (for the Alt-. of bash type Esc, then a dot); every other key goes to the
program.

Without the widget, `GhosttyVTTerminal` is a terminal to feed bytes to, and `GhosttyVTSession` a program running in one.
What goes wrong is a `GhosttyVTError`: a program that cannot be started, with the reason, or `GhosttyVTUnavailable` when
the VM has no plugin (`GhosttyVTPrimitives isAvailable`).

## Build

The VM: `pharo-vm`, configured with `-DFEATURE_PLUGIN_GHOSTTY=ON`. Then

```smalltalk
Metacello new baseline: 'GhosttyVT'; repository: 'tonel:///path/to/ghostty.st/src'; load.
```

in an image on that VM, which must find SDL2 and cairo 1.16 or later: the plugin uses the library that `CairoLibrary` finds,
and without it opening a terminal is a `GhosttyVTError` that says so. Or with the scripts:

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
| `src/GhosttyVT-Morphic` | `GhosttyVTMorph`, `GhosttyVTPainter`, `GhosttyVTFont` (shared by the painters), `GhosttyVTKeyMap` |
| `src/GhosttyVT-Tests` | terminal, real programs (bash, vim, htop), programs that flood the terminal, pixels, widget |

## A program that never stops printing

`yes`, `cat /dev/urandom` or worse does not freeze the image. One call of the plugin works for 3 ms and at most one step of
the terminal more. All sessions pump one after the other, and when they have worked for 3 ms together the image gets as
long for its other processes, unless it is idle (`GhosttyVTSession class>>#turn:`). Painting rests in the same way
(`GhosttyVTMorph class>>#paintSoon:`), and stops after 8 ms: a screen that takes longer, because it is large or each of its
cells has colors and accents of its own, is painted in several turns, and only then the next one is begun
(`GhosttyVTPainter>>#paint:focused:all:`). `GhosttyVTFloodTest` and `GhosttyVTPainterTest` measure it.

The user interrupt (Cmd-.) and errors stop one terminal, not the others: no session holds a lock that another process, such
as the user interface, waits for (`GhosttyVTSession class>>#uninterrupted:`). While a program floods, the interrupt usually
finds the process of that session.

What can still wait without a bound is the start of a program that is, or whose home directory is, on a network file system
that does not answer.

## Known limits

- No selection or copy with the mouse, no images, no blinking cursor.
- One font (DejaVu Sans Mono, on macOS Menlo) without fallback: it has no CJK characters. The plugin holds 64 fonts, one for each family and size.
- A row is painted at once. With hundreds of letters that were never shown before it can take up to 0.1 s, one time.
- The picture of a window is a Form, 2.8 MB for 120 x 40 cells and 8.1 MB for 200 x 60. Pharo stops to collect all its
  garbage, 0.2 s for this image, when it has allocated some 40 MB of such objects. So a window that is closed, or outgrows
  its Form, leaves it to the next one: opening, closing and resizing windows allocates nothing after the first ones. Those
  still count, and large windows can cause one such stop in a session.
- In a large world Pharo itself needs long to show anything: 40 to 60 ms from a key to its letter at 1920 x 1200 on the private
  X server while a terminal of 200 x 60 is flooded, and over 100 ms at 2560 x 1440 (`SIZE` in `scripts/x11/flood-window.sh`).
- A terminal has 131072 cells at most: in a window that is larger some rows stay empty.
- A session that is dropped without `close` lives until the VM ends. When the VM ends its programs are hung up (SIGHUP), and
  one that ignores that goes on without a terminal. Closing the window kills such a program after 2 seconds, if the VM still
  runs then.
- While a program floods a terminal, other input and output of the image is slower: a round trip over a socket within the
  image took 6.5 ms instead of 0.06 ms beside `yes`, and 32 MB took 70 ms instead of 30. Nothing is lost.
- AltGr is read when the image handles the key, not from the key itself: released within some milliseconds, or while the
  image is busy, it gives Esc and the plain key instead of the character.
- Each running program takes one of the VM's external semaphores, 256 by default (`Smalltalk vm maxExternalSemaphores:`).
- A user interrupt that finds the user interface process while it draws can freeze Pharo 15, also without any terminal: its
  `OSSDL2FormRenderer>>updateAreas:immediate:` holds a lock then, which the next user interface process waits for.
- Linux and macOS. On macOS the tests pass on Apple silicon, but nobody has worked with a window there yet: what the
  Option keys do, for one, is not tried.

## License

MIT. libghostty-vt is MIT too, by Mitchell Hashimoto and the Ghostty contributors; it is in the plugin, not in this repository.
