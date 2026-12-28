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
GhosttyVTMorphTest >> openEcho [
	"In a window, without its steps: only what the session asks for is painted."

	self run: 'while read x; do echo "<$x>"; done'.
	self currentWorld defer: [
		morph openInWindow.
		morph stopStepping ].
	self waitFor: [ morph isInWorld ]
]

{ #category : 'private' }
GhosttyVTMorphTest >> refreshAsRequested [
	"In the place of a terminal: the user interrupt, or an error, leaves the user interface process in a debugger and starts a new one."

	stopped := Processor activeProcess.
	MorphicUIManager new spawnNewProcess.
	stopped suspend
]

{ #category : 'private' }
GhosttyVTMorphTest >> run: aString [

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
	super tearDown
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testBackgroundPixels [

	self run: 'printf "\033[48;2;10;20;30m  \033[0m\033[38;2;255;0;0mM"; sleep 5'.
	self waitForText: 'M'.
	self assert: (self colorsInCellColumn: 0 row: 0) asSet asArray equals: #( 16r0A141E ).
	"the letter: pure red somewhere, antialiased edges, no green"
	self assert: ((self colorsInCellColumn: 2 row: 0) includes: 16rFF0000).
	self assert: ((self colorsInCellColumn: 2 row: 0) allSatisfy: [ :rgb | (rgb bitAnd: 16rFFFF) = 0 ])
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testClosedMorphStillDraws [

	| form |
	self run: 'sleep 5'.
	morph close.
	form := Form extent: 100 @ 100 depth: 32.
	morph fullDrawOn: form getCanvas.
	morph step.
	self assert: (form pixelValueAt: 90 @ 90) equals: (Color black pixelValueForDepth: 32)
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testControlKeyIsSentAndItsTextIsNot [

	| event |
	self run: 'trap "echo INT" INT; echo up; while :; do sleep 0.1; done'.
	self waitForText: 'up'.
	event := self key: 6 value: 99 buttons: UserInputEvent ctrlKeyMask.
	self assert: event wasHandled.
	self assert: event supressNextKeyPress.
	self waitForText: 'INT'
]

{ #category : 'tests' }
GhosttyVTMorphTest >> testCursorBesideTheGrid [
	"In 132 columns, of which the window shows 40."

	self run: 'printf "\033[?40h\033[?3h\033[10;100Hx"; read x; printf "\033[10;3H"; sleep 5'.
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

	self run: 'printf "ab\033[1;1H"; read x; printf "\033[5;5H"; sleep 5'.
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
GhosttyVTMorphTest >> testExtentResizesTheProgram [

	self run: 'echo up; read x; stty size; sleep 5'.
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
	self run: 'echo up; read x; stty size; sleep 5'.
	self waitForText: 'up'.
	painter := morph painter.
	morph extent: painter cellWidth * 1000 @ (painter cellHeight * 1000).
	morph session type: String cr.
	self waitForText: (GhosttyVTPrimitives maximumCells // 1000) printString , ' 1000'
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
	self run: 'read x; echo first; sleep 5'.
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
	self run: 'cat'.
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
GhosttyVTMorphTest >> testStuckPaintingStopsNoOther [

	Processor activeProcess == MorphicUIManager uiProcess ifTrue: [ ^ self skip ].
	self openEcho.
	self typeAndSee: 'before'.
	GhosttyVTMorph paintSoon: self.
	self waitFor: [ stopped notNil ].
	1 to: 3 do: [ :i | self typeAndSee: 'after ' , i printString ]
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
