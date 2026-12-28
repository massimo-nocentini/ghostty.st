"
Whatever a program prints, the image stays responsive: a process at the priority of the user interface, beside another one that computes all the time, wakes up every 5 ms.

The limit is 50 ms, in the best of three runs: a garbage collection of the image alone takes up to 40. `measurements` keeps what each test saw, for scripts/st/test.st to print.
"
Class {
	#name : 'GhosttyVTFloodTest',
	#superclass : 'TestCase',
	#instVars : [
		'sessions'
	],
	#classInstVars : [
		'measurements'
	],
	#category : 'GhosttyVT-Tests',
	#package : 'GhosttyVT-Tests'
}

{ #category : 'accessing' }
GhosttyVTFloodTest class >> measurements [

	^ measurements ifNil: [ measurements := OrderedCollection new ]
]

{ #category : 'private' }
GhosttyVTFloodTest >> closeAll [
	"Answer the longest time one took, in milliseconds."

	| longest |
	longest := 0.
	sessions do: [ :each |
		| start |
		start := Time microsecondClockValue.
		each close.
		longest := longest max: Time microsecondClockValue - start ].
	sessions := #(  ).
	^ longest / 1000.0
]

{ #category : 'programs' }
GhosttyVTFloodTest >> colorsAndClears [

	^ self started , 'exec yes "$(printf ''\033[31mred\033[2J\033[42mgreen\033[0m\033[H'')"'
]

{ #category : 'programs' }
GhosttyVTFloodTest >> columnSwitches [
	"Between 80 and 132 columns, the slowest sequence known, over 10 MB of colored history."

	^ 'for i in {1..150000}; do printf "\033[38;5;%dm%d" $((i&255)) $i; done; ' , self started , 'exec yes "$(printf ''\033[?40h\033[?3h\033[?3l'')"'
]

{ #category : 'private' }
GhosttyVTFloodTest >> flood: aString with: commands [

	| gap runs |
	runs := 0.
	[
	runs := runs + 1.
	gap := self measure: aString with: commands.
	gap < 50 or: [ runs = 3 ] ] whileFalse.
	self assert: gap < 50 description: 'The longest gap was ' , gap printString , ' ms'
]

{ #category : 'private' }
GhosttyVTFloodTest >> interruptFirst [
	"Answer how long the first program lives after Ctrl-C, in milliseconds."

	| start |
	start := Time microsecondClockValue.
	sessions first send: #[ 3 ].
	[ sessions first pty checkExit or: [ Time microsecondClockValue - start > 5000000 ] ] whileFalse: [ (Delay forMilliseconds: 1) wait ].
	^ Time microsecondClockValue - start / 1000.0
]

{ #category : 'programs' }
GhosttyVTFloodTest >> lineFeedsBetweenMargins [
	"Over a screen where each cell has an accent."

	^ 'for i in {1..5000}; do printf ''e\xcc\x81''; done; printf ''\033[?69h\033[2;120s\033[40;2H''; ' , self started , 'exec yes ""'
]

{ #category : 'private' }
GhosttyVTFloodTest >> longestGap [
	"The longest time between two ticks of a process at the priority of the user interface, in milliseconds. It should tick each 5 ms."

	| longest busy ticker |
	longest := 0.
	busy := [ [ 100 timesRepeat: [ 10 factorial ]. Processor yield ] repeat ] forkAt: Processor userSchedulingPriority.
	ticker := [
	          | last now |
	          last := Time microsecondClockValue.
	          [
	          (Delay forMilliseconds: 5) wait.
	          now := Time microsecondClockValue.
	          longest := longest max: now - last.
	          last := now ] repeat ] forkAt: Processor userSchedulingPriority.
	[ (Delay forMilliseconds: 2000) wait ] ensure: [
		ticker terminate.
		busy terminate ].
	^ longest / 1000.0
]

{ #category : 'private' }
GhosttyVTFloodTest >> measure: aString with: commands [

	| gap bytes interrupted closed |
	sessions := commands collect: [ :each | GhosttyVTSession run: { '/bin/bash'. '-c'. each } columns: 120 rows: 40 ].
	sessions do: [ :each | self waitForStartOf: each ].
	(Delay forMilliseconds: 200) wait.
	bytes := sessions inject: 0 into: [ :sum :each | sum + each bytesRead ].
	gap := self longestGap.
	bytes := (sessions inject: 0 into: [ :sum :each | sum + each bytesRead ]) - bytes.
	interrupted := self interruptFirst.
	closed := self closeAll.
	self class measurements add: (String streamContents: [ :out |
			 out
				 << aString;
				 << ': longest gap ';
				 << (gap printShowingDecimalPlaces: 1);
				 << ' ms, ';
				 << (bytes / 2000.0 printShowingDecimalPlaces: 1);
				 << ' KB/s, ended ';
				 << (interrupted printShowingDecimalPlaces: 1);
				 << ' ms after Ctrl-C, closed in ';
				 << (closed printShowingDecimalPlaces: 1);
				 << ' ms' ]).
	self assert: interrupted < 500.
	self assert: closed < 100.
	^ gap
]

{ #category : 'programs' }
GhosttyVTFloodTest >> randomBytes [

	^ self started , 'exec cat /dev/urandom'
]

{ #category : 'programs' }
GhosttyVTFloodTest >> repeats [

	^ self started , 'exec yes "$(printf ''a\033[65535b'')"'
]

{ #category : 'running' }
GhosttyVTFloodTest >> setUp [

	super setUp.
	sessions := #(  )
]

{ #category : 'programs' }
GhosttyVTFloodTest >> started [
	"A title, printed after what a program has to prepare."

	^ 'printf ''\033]2;started\007''; '
]

{ #category : 'running' }
GhosttyVTFloodTest >> tearDown [

	self closeAll.
	super tearDown
]

{ #category : 'tests' }
GhosttyVTFloodTest >> testColorsAndClears [

	self flood: 'colors and clears' with: { self colorsAndClears }
]

{ #category : 'tests' }
GhosttyVTFloodTest >> testColumnSwitches [

	self flood: '80/132 columns' with: { self columnSwitches }
]

{ #category : 'tests' }
GhosttyVTFloodTest >> testEightAtOnce [

	self flood: 'eight times yes' with: ((1 to: 8) collect: [ :i | self yes ])
]

{ #category : 'tests' }
GhosttyVTFloodTest >> testFourAtOnce [

	self flood: 'yes, random bytes, colors and repeats at once' with: {
			self yes.
			self randomBytes.
			self colorsAndClears.
			self repeats }
]

{ #category : 'tests' }
GhosttyVTFloodTest >> testLineFeedsBetweenMargins [

	self flood: 'line feeds between margins, accents in all cells' with: { self lineFeedsBetweenMargins }
]

{ #category : 'tests' }
GhosttyVTFloodTest >> testRandomBytes [

	self flood: 'random bytes' with: { self randomBytes }
]

{ #category : 'tests' }
GhosttyVTFloodTest >> testRepeats [

	self flood: 'repeat 65535' with: { self repeats }
]

{ #category : 'tests' }
GhosttyVTFloodTest >> testSilence [
	"What the image does by itself, to compare."

	self flood: 'silence' with: { self started , 'exec sleep 100' }
]

{ #category : 'tests' }
GhosttyVTFloodTest >> testYes [

	self flood: 'yes' with: { self yes }
]

{ #category : 'private' }
GhosttyVTFloodTest >> waitForStartOf: aSession [
	"Random bytes may have changed the title again."

	| start |
	start := Time millisecondClockValue.
	[
	aSession updateFrame.
	aSession terminal titleChanges > 0 ] whileFalse: [
		(Time millisecondsSince: start) > 8000 ifTrue: [ ^ self fail: 'The program does not start' ].
		(Delay forMilliseconds: 20) wait ]
]

{ #category : 'programs' }
GhosttyVTFloodTest >> yes [

	^ self started , 'exec yes'
]
