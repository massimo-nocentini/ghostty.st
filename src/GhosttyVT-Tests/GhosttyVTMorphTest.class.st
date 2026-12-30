"
The widget, mostly without a window: events in, pixels out.
"
Class {
	#name : 'GhosttyVTMorphTest',
	#superclass : 'TestCase',
	#instVars : [
		'morph',
		'stopped'
	],
	#category : 'GhosttyVT-Tests',
	#package : 'GhosttyVT-Tests'
}

{ #category : 'private' }
GhosttyVTMorphTest >> colorsInCellColumn: x row: y [

	| painter form origin |
	painter := morph painter.
	origin := x * painter cellWidth @ (y * painter cellHeight).
	form := Form extent: painter cellWidth @ painter cellHeight depth: 32.
	form getCanvas drawImage: painter form at: 0 @ 0 sourceRect: (origin extent: form extent).
	^ (0 to: form height - 1) flatCollect: [ :py | (0 to: form width - 1) collect: [ :px | (form pixelValueAt: px @ py) bitAnd: 16rFFFFFF ] ]
]

{ #category : 'private' }
GhosttyVTMorphTest >> inTheWorld: aBlock [
	"In the user interface process, where nothing else paints meanwhile."

	| done error |
	done := false.
	self currentWorld defer: [
		[ aBlock on: Exception do: [ :each |
			error := each freeze.
			each return ] ] ensure: [ done := true ] ].
	self waitFor: [ done ].
	error ifNotNil: [ error signal ]
]

{ #category : 'private' }
GhosttyVTMorphTest >> key: scanCode value: keyValue buttons: buttons [

	| event |
	event := KeyboardEvent new
		         setType: #keyDown
		         buttons: buttons
		         position: 0 @ 0
		         keyValue: keyValue
		         charCode: keyValue
		         hand: nil
		         stamp: 0.
	event scanCode: scanCode.
	morph handleKeyDown: event.
	^ event
]

{ #category : 'private' }
GhosttyVTMorphTest >> openInWorldOfItsOwn [
	"Answer a block that draws the damage of a world of our own and checks the terminal in it: what stands there is the picture, and the background around it. The image may run without a display."

	| world canvas |
	world := WorldMorph new
		         extent: 700 @ 500;
		         color: Color red;
		         borderWidth: 0;
		         yourself.
	world worldState resetDamageRecorder.
	canvas := (Form extent: world extent depth: 32) getCanvas.
	morph position: 21 @ 13.
	world addMorph: morph.
	world changed.
	^ [
	  | expected |
	  morph refresh.
	  [ morph painter hasRowsLeft ] whileTrue: [ morph refresh ].
	  world worldState drawWorld: world submorphs: world submorphs invalidAreasOn: canvas.
	  expected := Form extent: canvas extent depth: 32.
	  expected
		  fillColor: Color red;
		  fill: morph bounds fillColor: morph backgroundColor.
	  expected getCanvas clipBy: morph bounds during: [ :clipped | clipped drawImage: morph painter picture at: morph topLeft ].
	  self assert: canvas form bits = expected bits ]
]

{ #category : 'private' }
GhosttyVTMorphTest >> openEcho [
	"In a window, without its steps: only what the session asks for is painted."

	self runShell: 'while read x; do echo "<$x>"; done'.
	self currentWorld defer: [
		morph openInWindow.
		morph stopStepping ].
	self waitFor: [ morph isInWorld ]
]

{ #category : 'private' }
GhosttyVTMorphTest >> openLarge [
	"In a window, without its steps, and never painted in one turn. The program lives longer than a test waits: its end asks for a refresh, too."

	self runShell: 'read x; bash -c ''for i in {1..40000}; do printf "\033[38;5;%dmx" $((i&255)); done''; read x; printf "\033[Hend"; sleep 20'.
	self inTheWorld: [
		morph releasePainter.
		morph instVarNamed: 'painter' put: (GhosttyVTOneCallPainter fontName: GhosttyVTPainter defaultFontName size: 14).
		morph openInWindow.
		morph stopStepping.
		morph window extent: (morph painter cellWidth * 410) @ (morph painter cellHeight * 110) ].
	self waitFor: [ morph session terminal columns > 390 ]. "the window gives its panes their size later"
	morph session type: String cr.
	self waitFor: [ (morph session terminal lineAt: 90) trimBoth isNotEmpty ]
]

{ #category : 'private' }
GhosttyVTMorphTest >> refreshAsRequested [
	"In the place of a terminal: the user interrupt, or an error, leaves the user interface process in a debugger and starts a new one."

	stopped := Processor activeProcess.
	MorphicUIManager new spawnNewProcess.
	stopped suspend
]

{ #category : 'private' }
GhosttyVTMorphTest >> runShell: aString [

	morph := GhosttyVTMorph run: { '/bin/sh'. '-c'. aString } columns: 40 rows: 10
]

{ #category : 'private' }
GhosttyVTMorphTest >> screen [

	morph refresh.
	^ morph session terminal screenText
]

{ #category : 'running' }
GhosttyVTMorphTest >> tearDown [

	morph ifNotNil: [
		morph window ifNotNil: [ :window | self currentWorld defer: [ window delete ] ].
		morph close ].
	stopped ifNotNil: [ stopped terminate ].
	super tearDown.
	Smalltalk garbageCollect. "or it comes during the floods of GhosttyVTFloodTest, and counts as their gap"
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testBackgroundPixels [

	self runShell: 'printf "\033[48;2;10;20;30m  \033[0m\033[38;2;255;0;0mM"; sleep 5'.
	self waitForText: 'M'.
	self assert: (self colorsInCellColumn: 0 row: 0) asSet asArray equals: #( 16r0A141E ).
	"the letter: pure red somewhere, antialiased edges, no green"
	self assert: ((self colorsInCellColumn: 2 row: 0) includes: 16rFF0000).
	self assert: ((self colorsInCellColumn: 2 row: 0) allSatisfy: [ :rgb | (rgb bitAnd: 16rFFFF) = 0 ])
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testClosedWhileItIsPainted [
	"By another process. The painter goes when the painting ends, not under it."

	| painter closed |
	self runShell: 'sleep 5'.
	morph releasePainter.
	painter := GhosttyVTInterruptedPainter interruption: [ :call |
		           morph close.
		           self assert: painter form notNil.
		           closed := true ].
	morph instVarNamed: 'painter' put: painter.
	morph refresh.
	self assert: closed.
	self assert: morph painter isNil.
	self assert: painter form isNil
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testClosedMorphStillDraws [

	| form |
	self runShell: 'sleep 5'.
	morph close.
	form := Form extent: 100 @ 100 depth: 32.
	morph fullDrawOn: form getCanvas.
	morph step.
	self assert: (form pixelValueAt: 90 @ 90) equals: (Color black pixelValueForDepth: 32)
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testControlKeyIsSentAndItsTextIsNot [

	| event |
	self runShell: 'trap "echo INT" INT; echo up; while :; do sleep 0.1; done'.
	self waitForText: 'up'.
	event := self key: 6 value: 99 buttons: UserInputEvent ctrlKeyMask.
	self assert: event wasHandled.
	self assert: event supressNextKeyPress.
	self waitForText: 'INT'
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testCursorBesideTheGrid [
	"In 132 columns, of which the window shows 40."

	self runShell: 'printf "\033[?40h\033[?3h\033[10;100Hx"; read x; printf "\033[10;3H"; sleep 5'.
	self waitFor: [ morph refresh. morph session terminal cursorColumn = 100 ].
	self deny: morph session terminal isCursorVisible.
	morph keyboardFocusChange: true.
	morph session type: String cr.
	self waitFor: [ morph refresh. morph session terminal isCursorVisible ].
	self assert: morph session terminal cursorColumn equals: 2.
	self assert: (self colorsInCellColumn: 2 row: 9) first equals: morph session terminal cursorColor
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testCursorLeavesNoTrace [

	self runShell: 'printf "ab\033[1;1H"; read x; printf "\033[5;5H"; sleep 5'.
	self waitForText: 'ab'.
	morph keyboardFocusChange: true.
	morph refresh.
	self assert: morph session terminal cursorColumn equals: 0.
	self assert: (self colorsInCellColumn: 0 row: 0) first equals: morph session terminal cursorColor.
	morph session type: String cr.
	self waitFor: [ morph refresh. morph session terminal cursorRow = 4 ].
	self assert: (self colorsInCellColumn: 0 row: 0) first equals: morph session terminal defaultBackground.
	self assert: (self colorsInCellColumn: 4 row: 4) first equals: morph session terminal cursorColor
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testClosedBetweenTheTurns [

	| live |
	self openLarge.
	live := GhosttyVTPrimitives primInfo last at: 1.
	self inTheWorld: [
		morph painter paint: morph session terminal focused: false all: true.
		self assert: morph painter hasRowsLeft.
		morph window delete ].
	self waitFor: [ (GhosttyVTPrimitives primInfo last at: 1) = (live - 1) ].
	self assert: morph painter isNil.
	morph refresh
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testDrawingRests [
	"To show a picture takes as long as to paint it."

	self runShell: 'sleep 5'.
	self inTheWorld: [
		| form start |
		form := Form extent: 400 @ 200 depth: 32.
		GhosttyVTMorph addRestFrom: Time microsecondClockValue.
		start := GhosttyVTMorph classVarNamed: 'RestEnd'.
		morph fullDrawOn: form getCanvas.
		self assert: (GhosttyVTMorph classVarNamed: 'RestEnd') > start ]
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testEachChangeIsShown [
	"In the world, and not only in the painter's form."

	| check next cell |
	self runShell: 'read x; printf "one\r\ntwo"; read x; printf "\033]11;#203040\a"; read x; printf "\033]10;#80ff80\a\033[?5h"; read x; printf "\033[?5l\033]110\a\033]111\a"; read x; printf "\033[44m\033[2J"; sleep 5'.
	cell := morph painter cellWidth @ morph painter cellHeight.
	self inTheWorld: [
		check := self openInWorldOfItsOwn.
		check value ].
	next := [
	        | number |
	        number := morph session bytesRead.
	        morph session type: String cr.
	        "the echo, and what is printed after it"
	        self waitFor: [ morph session bytesRead > (number + 2) ].
	        self inTheWorld: check ].
	next value.
	self assert: ((morph session terminal lineAt: 1) beginsWith: 'one').
	"margins at the right and the bottom"
	{ 50 @ 12. 60 @ 20. 30 @ 8. 45 @ 9 } do: [ :size |
		self inTheWorld: [
			morph extent: size * cell + (5 @ 9).
			check value.
			self assert: morph session terminal columns @ morph session terminal rows equals: size ] ].
	"the default colors, alone, together and exchanged"
	#( 16r203040 16r80FF80 0 ) do: [ :background |
		next value.
		self assert: morph session terminal defaultBackground equals: background ].
	next value.
	self assert: (self colorsInCellColumn: 9 row: 5) asSet size equals: 1.
	self inTheWorld: [
		morph extent: 20 @ 5 * cell + (3 @ 3).
		check value ]
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testExtentResizesTheProgram [

	self runShell: 'echo up; read x; stty size; sleep 5'.
	self waitForText: 'up'.
	morph extent: morph painter cellWidth * 50 + 3 @ (morph painter cellHeight * 12 + 5).
	morph session type: String cr.
	self waitForText: '12 50'
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testFailedStartReleasesTheTerminal [

	| live |
	"the programs of other tests may still be ending"
	self waitFor: [ (GhosttyVTPrimitives primInfo last at: 4) = 0 ].
	live := GhosttyVTPrimitives primInfo last.
	self should: [ GhosttyVTMorph run: #( '/no/such/program' ) columns: 40 rows: 10 ] raise: GhosttyVTError.
	self assert: GhosttyVTPrimitives primInfo last equals: live
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testHugeWindow [
	"Larger than the largest terminal: some rows stay empty."

	| painter |
	self runShell: 'echo up; read x; stty size; sleep 5'.
	self waitForText: 'up'.
	painter := morph painter.
	morph extent: painter cellWidth * 1000 @ (painter cellHeight * 1000).
	morph session type: String cr.
	self waitForText: (GhosttyVTPrimitives maximumCells // 1000) printString , ' 1000'
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testLargeWindowIsPaintedToItsEnd [
	"In several turns, also when the size changes between two of them."

	| columns |
	self openLarge.
	self waitUntilPainted.
	columns := morph session terminal columns.
	self inTheWorld: [
		morph painter paint: morph session terminal focused: false all: true.
		self assert: morph painter hasRowsLeft.
		morph window extent: morph window extent - (60 @ 60) ].
	self waitFor: [ morph session terminal columns < columns ].
	self waitUntilPainted.
	morph session type: String cr.
	self waitFor: [ (morph session terminal lineAt: 0) beginsWith: 'end' ].
	self waitUntilPainted
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testNoGarbageOfForms [
	"The pixels of each window are megabytes in old space. Dropping them made the image stop for a full collection each ten windows or so."

	| used collections size |
	used := [ (Smalltalk vm parameterAt: 1) - (Smalltalk vm parameterAt: 54) ].
	Smalltalk garbageCollect.
	size := used value.
	collections := Smalltalk vm fullGCCount.
	20 timesRepeat: [
		self inTheWorld: [ morph := GhosttyVTMorph run: #( '/bin/sleep' '5' ) columns: 80 rows: 24.
			morph openInWindow; refresh.
			morph window delete ].
		morph close ].
	self inTheWorld: [ morph := (GhosttyVTMorph run: #( '/bin/sleep' '5' ) columns: 80 rows: 24) openInWindow ].
	(0 to: 60) do: [ :i |
		| step |
		step := (i \\ 30 - 15) abs.
		self inTheWorld: [
			morph window extent: 60 + (4 * step) * morph painter cellWidth @ (18 + step * morph painter cellHeight) + (morph window extent - morph extent).
			morph window fullBounds.
			morph refresh ] ].
	size := used value - size.
	self assert: Smalltalk vm fullGCCount equals: collections.
	self assert: size < 16000000 description: 'Old space has grown by ' , size printString
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testOpeningKeepsTheScreen [
	"The panes are small while the window opens. A program that begins in that moment, as vim did, may never learn that the terminal had another size, and what a smaller one cut off was missing."

	morph := GhosttyVTMorph run: #( '/bin/sh' '-c' 'printf "\033[?1049h\033[Hfirst\033[24;74Hthe end"; sleep 5' ) columns: 80 rows: 24.
	self waitForText: 'the end'.
	self inTheWorld: [ morph openInWindow ].
	self waitUntilPainted.
	(Delay forMilliseconds: 100) wait.
	self assert: morph session terminal columns @ morph session terminal rows equals: 80 @ 24.
	self assert: ((morph session terminal lineAt: 0) beginsWith: 'first').
	self assert: ((morph session terminal lineAt: 23) endsWith: 'the end')
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testOutputDuringAPicture [
	"A picture that is begun is finished first, or a flood would never let the last rows be painted. What comes meanwhile is painted next, though nobody asks once more."

	self openLarge.
	self waitUntilPainted.
	self inTheWorld: [
		| number bytes |
		morph painter paint: morph session terminal focused: false all: true.
		self assert: morph painter hasRowsLeft.
		number := morph session terminal frameNumber.
		bytes := morph session bytesRead.
		morph session type: String cr.
		[ morph session bytesRead > (bytes + 2) ] whileFalse: [ (Delay forMilliseconds: 5) wait ].
		"the request of the output is used up by the picture"
		[ morph painter hasRowsLeft ] whileTrue: [
			self deny: (GhosttyVTMorph classVarNamed: 'PaintQueue') isEmpty.
			GhosttyVTMorph paintNext ].
		self assert: morph session terminal frameNumber equals: number ].
	self waitFor: [ (morph session terminal lineAt: 0) beginsWith: 'end' ].
	self waitUntilPainted
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testOutputIsPaintedInTheWorld [

	self openEcho.
	1 to: 5 do: [ :i | self typeAndSee: i printString ]
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testPaintingRests [
	"All terminals wait after painting, and none is forgotten."

	| other shown |
	self runShell: 'read x; echo first; sleep 5'.
	other := GhosttyVTMorph run: #( '/bin/sh' '-c' 'read x; echo second; sleep 5' ) columns: 40 rows: 10.
	[
	"only now, because a new widget paints what is there already"
	{ morph. other } do: [ :each | each session type: String cr ].
	self waitFor: [ { morph. other } allSatisfy: [ :each | each session bytesRead > 'second' size ] ].
	shown := [ { morph. other } count: [ :each | each session terminal screenText trimBoth isNotEmpty ] ].
	GhosttyVTMorph addRestFrom: Time microsecondClockValue - 200000.
	GhosttyVTMorph paintSoon: morph.
	GhosttyVTMorph paintSoon: other.
	(Delay forMilliseconds: 50) wait.
	self assert: shown value equals: 0.
	self waitFor: [ shown value = 2 ] ] ensure: [ other close ]
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testPlainKeyWaitsForItsText [

	| event |
	self runShell: 'cat'.
	event := self key: 4 value: 97 buttons: 0.
	self assert: event wasHandled.
	self deny: event supressNextKeyPress == true.
	morph handleKeystroke: (KeyboardEvent new
			 setType: #keystroke
			 buttons: 0
			 position: 0 @ 0
			 keyValue: 97
			 charCode: 97
			 hand: nil
			 stamp: 0).
	self waitForText: 'a'
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testResizedDuringAPicture [
	"The rest of the old picture is not painted: there is nothing to paint before the next frame."

	self openLarge.
	self waitUntilPainted.
	self inTheWorld: [
		| number |
		morph painter paint: morph session terminal focused: false all: true.
		self assert: morph painter hasRowsLeft.
		number := morph session terminal frameNumber.
		morph extent: morph extent - (60 @ 60).
		self assert: morph session terminal frameNumber equals: number + 1 ]
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testStoppedPaintingIsShown [
	"The user interrupt finds the process after some rows were painted, and the program prints nothing more."

	self runShell: 'sleep 5'.
	self inTheWorld: [
		| check process |
		check := self openInWorldOfItsOwn.
		morph extent: 200 @ 60 * (morph painter cellWidth @ morph painter cellHeight).
		check value.
		morph session terminal feed: Character escape asString , '[41m' , Character escape asString , '[2J'.
		morph releasePainter.
		morph instVarNamed: 'painter' put: (GhosttyVTInterruptedPainter interruption: [ :call | call = 2 ifTrue: [ Processor activeProcess suspend ] ]).
		process := [ [ morph refresh. morph painter hasRowsLeft ] whileTrue ] forkAt: Processor activePriority + 1.
		self assert: process isSuspended.
		process terminate.
		check value ]
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testStuckPaintingStopsNoOther [

	Processor activeProcess == MorphicUIManager uiProcess ifTrue: [ ^ self skip ].
	self openEcho.
	self typeAndSee: 'before'.
	GhosttyVTMorph paintSoon: self.
	self waitFor: [ stopped notNil ].
	1 to: 3 do: [ :i | self typeAndSee: 'after ' , i printString ]
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testWindowTitleAtTheEnd [

	self openEcho.
	self inTheWorld: [ morph session send: #[ 4 ]. "Ctrl-D: the shell ends" ].
	self waitFor: [ morph window label = 'ghostty (ended, status 0)' ]
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testWindowTitleOfAStoppedSession [
	"The user interrupt ends the process of the session, not the program."

	self openEcho.
	(morph session instVarNamed: 'process') terminate.
	self inTheWorld: [ morph refresh ].
	self assert: morph window label equals: 'ghostty (stopped)'.
	self deny: morph session pty checkExit
]

{ #category : 'private' }
GhosttyVTMorphTest >> typeAndSee: aString [
	"See it in the image's copy of the screen, which only a refresh changes."

	morph session type: aString , String cr.
	self waitFor: [ morph session terminal screenText includesSubstring: '<' , aString , '>' ]
]

{ #category : 'private' }
GhosttyVTMorphTest >> waitFor: aBlock [

	| start |
	start := Time millisecondClockValue.
	[ aBlock value ] whileFalse: [
		(Time millisecondsSince: start) > 8000 ifTrue: [ ^ self fail: 'Timeout. Screen: ' , (morph ifNil: [ '' ] ifNotNil: [ self screen trimRight ]) ].
		"a browser runs the tests in the user interface process itself"
		Processor activeProcess == MorphicUIManager uiProcess ifTrue: [ self currentWorld doOneCycle ].
		(Delay forMilliseconds: 20) wait ]
]

{ #category : 'private' }
GhosttyVTMorphTest >> waitForText: aString [

	self waitFor: [ self screen includesSubstring: aString ]
]

{ #category : 'private' }
GhosttyVTMorphTest >> waitUntilPainted [
	"All of the last frame, as a painter does that starts with it."

	| other |
	other := GhosttyVTPainter fontName: GhosttyVTPainter defaultFontName size: 14.
	[
	self waitFor: [
		| isSame |
		self inTheWorld: [
			isSame := morph painter hasRowsLeft not.
			isSame ifTrue: [
				other paint: morph session terminal focused: (morph instVarNamed: 'focused') all: true.
				[ other hasRowsLeft ] whileTrue: [ other paint: morph session terminal focused: (morph instVarNamed: 'focused') all: false ].
				isSame := other picture bits = morph painter picture bits ] ].
		isSame ] ] ensure: [ other release ]
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testWindowTitle [

	self openEcho.
	self assert: morph window label equals: 'ghostty'.
	self inTheWorld: [ morph showTitle: 'vim'. self assert: morph window label equals: 'vim'. morph showTitle: '' ].
	self assert: morph window label equals: 'ghostty'
]
