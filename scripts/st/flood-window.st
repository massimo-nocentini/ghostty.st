"While programs flood their terminals, letters are typed in another window, by xdotool and the X server. Prints how long a letter took from the command to xdotool until the world cycle after the one that inserted it, and the longest gap of a process that should tick every 5 ms; first without the floods, to compare. Exits 1 when a letter is missing or took more than 100 ms.
With SIZE the terminals have so many columns and rows, or are maximized ('full'), and the world fills the screen: the larger that is, the longer Pharo itself takes to show it, as the time without the floods tells.
scripts/x11/flood-window.sh starts it."
| out programs letters execute type terminals presenter window shown bad size screen |
out := Stdio stdout. bad := 0.
letters := 'the quick brown fox jumps over the lazy dog ' reject: [ :c | c = $  ].
programs := {
	'exec yes'.
	'exec cat /dev/urandom'.
	'exec yes "$(printf ''\033[31mred\033[2J\033[42mgreen\033[0m\033[H'')"'.
	'exec yes "$(printf ''a\033[65535b'')"' } first: (OSEnvironment current at: 'FLOODS' ifAbsent: [ '1' ]) asInteger.
size := OSEnvironment current at: 'SIZE' ifAbsent: [ nil ].
execute := [ :command | | session |
	session := GhosttyVTSession run: { '/bin/bash'. '-c'. command } columns: 80 rows: 24.
	[ session isRunning ] whileTrue: [ (Delay forMilliseconds: 20) wait ]. session updateFrame.
	[ session terminal screenText trimBoth ] ensure: [ session close ] ].
type := [ :label | | file ticker longest starts times |
	file := FileReference newTempFilePrefix: 'keys-' suffix: '.txt'.
	presenter text: ''. (Delay forMilliseconds: 200) wait. shown := OrderedCollection new. longest := 0.
	ticker := [ | last now | last := Time microsecondClockValue. [ (Delay forMilliseconds: 5) wait. now := Time microsecondClockValue. longest := longest max: now - last. last := now ] repeat ] forkAt: Processor userSchedulingPriority.
	"one xdotool reads all the keys, so that its start does not count; nor does the writing of the file, which can wait for the disk"
	execute value: 'exec 3> >("$XDO" -); sleep 0.5; for c in ' , (' ' join: (letters asArray collect: [ :c | c asString ])) , '; do t=$EPOCHREALTIME; echo "key $c" >&3; echo ${t/[.,]/} >> ' , file fullName , '; sleep 0.08; done'.
	(Delay forMilliseconds: 300) wait. ticker terminate.
	starts := file contents lines collect: [ :line | line asInteger ]. file ensureDelete.
	(presenter text = letters and: [ shown size = letters size ])
		ifFalse: [ bad := bad + 1. out << label << ': LETTERS MISSING, ' << shown size printString << ' of ' << letters size printString << ': ' << presenter text; lf ]
		ifTrue: [
			"microseconds since 1970, UTC, for both"
			times := shown with: starts collect: [ :a :b | a - b / 1000.0 ].
			times max > 100 ifTrue: [
				bad := bad + 1.
				"with the time of each command, as milliseconds since the first, to see what else happened then"
				times with: starts do: [ :a :b | out << (b - starts first // 1000) printString << ':' << a rounded printString << ' ' ]. out lf ].
			times := times sorted.
			out << label << ': key to letter, median ' << (times at: times size // 2) rounded printString << ' ms, longest ' << times last rounded printString << ' ms; longest gap ' << (longest / 1000.0) rounded printString << ' ms'; lf ] ].
[ [
(Delay forSeconds: 2) wait.
size ifNotNil: [
	screen := (execute value: 'exec "$XDO" getdisplaygeometry') substrings: ' '.
	self currentWorld defer: [ (self currentWorld worldState worldRenderer instVarNamed: 'osWindow') bounds: (0 @ 0 corner: screen first asInteger @ screen second asInteger) ].
	(Delay forSeconds: 2) wait ].
self currentWorld defer: [
	self currentWorld submorphs do: [ :each | each isSystemWindow ifTrue: [ each delete ] ].
	terminals := OrderedCollection new.
	presenter := SpTextPresenter new.
	presenter whenTextChangedDo: [ self currentWorld defer: [ shown ifNotNil: [ shown add: Time primUTCMicrosecondsClock - 2177452800000000 ] ] ].
	window := presenter open. window title: 'Type here'. window window position: 20 @ 30; extent: 420 @ 160. presenter takeKeyboardFocus ].
(Delay forSeconds: 1) wait.
type value: 'quiet'.
self currentWorld defer: [
	programs withIndexDo: [ :each :i | | m |
		m := GhosttyVTMorph openOn: { '/bin/bash'. '-c'. each }. terminals add: m.
		m window position: (i - 1 \\ 2 * 475 + 20) @ (i - 1 // 2 * 215 + 200); extent: 460 @ 205.
		size = 'full' ifTrue: [ m window maximize ].
		(size notNil and: [ size ~= 'full' ]) ifTrue: [ | columns rows |
			columns := (size copyUpTo: $x) asInteger. rows := (size copyAfter: $x) asInteger.
			m window position: 20 @ 30 * i; extent: (columns * m painter cellWidth) @ (rows * m painter cellHeight) + (m window extent - m extent) ] ].
	window window activate. presenter takeKeyboardFocus ].
(Delay forSeconds: 1) wait.
size ifNotNil: [ out << 'in a world of ' << self currentWorld extent printString << ', terminals of ' << (' ' join: (terminals collect: [ :m | m session terminal columns printString , 'x' , m session terminal rows printString ])); lf ].
type value: programs size printString , ' flooding'.
OSEnvironment current at: 'SHOT' ifPresent: [ :file | execute value: '"$(dirname "$XDO")/shot.sh" ' , file ].
out << 'KB/s: ' << (' ' join: (terminals collect: [ :m | | b | b := m session bytesRead. (Delay forSeconds: 1) wait. (m session bytesRead - b // 1000) printString ])); lf.
terminals do: [ :m | self currentWorld defer: [ m window delete ] ]. (Delay forSeconds: 1) wait.
terminals do: [ :m | m session isCurrent ifTrue: [ bad := bad + 1. out << 'NOT CLOSED'; lf ] ].
] on: Error do: [ :e | bad := bad + 1. out << e class name << ': ' << e messageText asString; lf; << e signalerContext shortStack; lf ].
out << (bad = 0 ifTrue: [ 'OK' ] ifFalse: [ 'FAILED' ]); lf; flush.
Smalltalk exit: (bad = 0 ifTrue: [ 0 ] ifFalse: [ 1 ]) ] forkAt: Processor userInterruptPriority
