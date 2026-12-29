"Speed, and a stress run: the JIT, the garbage collector and the plugin together."
| out t p text ms n s start sessions paintAll world |
out := Stdio stdout.
t := GhosttyVTTerminal columns: 120 rows: 40. p := GhosttyVTPainter fontName: GhosttyVTPainter defaultFontName size: 14.
paintAll := [ p paint: t focused: true all: true. [ p hasRowsLeft ] whileTrue: [ p paint: t focused: true all: false ] ].
world := (Form extent: 1280 @ 900 depth: 32) getCanvas.
text := String streamContents: [ :st | 1 to: 40 do: [ :y | 1 to: 12 do: [ :x | st << Character escape asString << '[' << (30 + (x + y \\ 8)) printString << 'm' << 'word' << (x * y \\ 1000) printString << ' ' ]. y < 40 ifTrue: [ st crlf ] ] ].
text := (Character escape asString , '[H' , text) utf8Encoded.
ms := [ 500 timesRepeat: [ t feed: text; updateFrame ] ] timeToRun asMilliSeconds. out << 'feed + frame, 120x40 full screen: ' << (ms / 500.0 printShowingDecimalPlaces: 3) << ' ms'; lf.
ms := [ 200 timesRepeat: paintAll ] timeToRun asMilliSeconds. out << 'paint, 120x40 full screen (480 color runs): ' << (ms / 200.0 printShowingDecimalPlaces: 3) << ' ms'; lf.
ms := [ 200 timesRepeat: [ paintAll value. world drawImage: p form at: 10 @ 10 sourceRect: (0 @ 0 extent: (p extentFor: t)) ] ] timeToRun asMilliSeconds. out << 'the same, and shown: ' << (ms / 200.0 printShowingDecimalPlaces: 3) << ' ms'; lf.
ms := [ 2000 timesRepeat: [ t feed: 'x'. t updateFrame. p paint: t focused: true all: false ] ] timeToRun asMilliSeconds. out << 'one key echoed (1 row): ' << (ms / 2000.0 printShowingDecimalPlaces: 3) << ' ms'; lf.
s := GhosttyVTSession run: #( '/bin/sh' '-c' 'head -c 100000000 /dev/zero | tr "\\0" "x" | fold -w 100' ) columns: 120 rows: 40.
ms := [ [ s isRunning ] whileTrue: [ (Delay forMilliseconds: 10) wait ] ] timeToRun asMilliSeconds. out << 'pty throughput: ' << (s bytesRead / 1000.0 / ms printShowingDecimalPlaces: 1) << ' MB/s'; lf. s close.
start := Time millisecondClockValue. n := 0.
[ (Time millisecondsSince: start) < 20000 ] whileTrue: [ | m |
	sessions := (1 to: 4) collect: [ :i | GhosttyVTMorph run: { '/bin/bash'. '--norc'. '-c'. 'for i in $(seq 300); do printf "\033[$((i%20+1));1H\033[3$((i%8))m line $i é中 \033[0m"; done; seq 3000; ls -lR --color=always /usr/share/doc 2>/dev/null | head -3000' } columns: 80 + i rows: 24 ].
	[ sessions anySatisfy: [ :e | e session isRunning ] ] whileTrue: [
		sessions do: [ :e | e refresh. e extent: (400 + 400 atRandom) @ (200 + 300 atRandom) ].
		(Delay forMilliseconds: 3) wait ].
	sessions do: [ :e | e session pty exitStatus = 0 ifFalse: [ out << 'BAD EXIT ' << e session pty exitStatus printString; lf ]. e close ].
	Smalltalk garbageCollect. n := n + 4 ].
out << 'stress: ' << n printString << ' terminals in 20 s'; lf.
(Delay forMilliseconds: 500) wait.
out << 'descriptors left: ' << ('/proc/self/fd' asFileReference children size) printString << ', left in the plugin (terminals, programs, painters, children, replies dropped): ' << GhosttyVTPrimitives primInfo last printString; lf.
