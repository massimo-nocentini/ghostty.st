"
The widget, without a window: events in, pixels out.
"
Class {
	#name : 'GhosttyVTMorphTest',
	#superclass : 'TestCase',
	#instVars : [
		'morph'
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

	morph ifNotNil: [ morph close ].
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

{ #category : 'private' }
GhosttyVTMorphTest >> waitFor: aBlock [

	| start |
	start := Time millisecondClockValue.
	[ aBlock value ] whileFalse: [
		(Time millisecondsSince: start) > 8000 ifTrue: [ ^ self fail: 'Timeout. Screen: ' , self screen trimRight ].
		(Delay forMilliseconds: 20) wait ]
]

{ #category : 'private' }
GhosttyVTMorphTest >> waitForText: aString [

	self waitFor: [ self screen includesSubstring: aString ]
]
