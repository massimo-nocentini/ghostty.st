"
What the painter leaves in its Form. Pictures are only compared with others of the same run: each version of cairo has pixels of its own.
"
Class {
	#name : 'GhosttyVTPainterTest',
	#superclass : 'TestCase',
	#instVars : [
		'terminals',
		'painters'
	],
	#category : 'GhosttyVT-Tests',
	#package : 'GhosttyVT-Tests'
}

{ #category : 'private' }
GhosttyVTPainterTest >> fontOf: aPainter [

	^ aPainter instVarNamed: 'font'
]

{ #category : 'private' }
GhosttyVTPainterTest >> livePainters [
	"Of the plugin, in the whole image."

	^ GhosttyVTPrimitives primInfo last at: 3
]

{ #category : 'private' }
GhosttyVTPainterTest >> paint: aPainter with: aTerminal [
	"Until nothing is left. Answer how many turns it took."

	| turns |
	turns := 0.
	[
	aPainter paint: aTerminal focused: true all: false.
	turns := turns + 1.
	aPainter hasRowsLeft ] whileTrue.
	^ turns
]

{ #category : 'private' }
GhosttyVTPainterTest >> painter [

	^ self painterOfSize: 14
]

{ #category : 'private' }
GhosttyVTPainterTest >> painterOfSize: aNumber [

	^ painters add: (GhosttyVTPainter fontName: GhosttyVTPainter defaultFontName size: aNumber)
]

{ #category : 'private' }
GhosttyVTPainterTest >> pixelsOf: aTerminal [
	"As a new painter paints them."

	| painter |
	painter := self painter.
	self paint: painter with: aTerminal.
	^ painter picture bits
]

{ #category : 'private' }
GhosttyVTPainterTest >> randomTextFor: random rows: rows [
	"Rows with every look, wide characters, accents and lines, of which nothing scrolls."

	| escape |
	escape := Character escape asString.
	^ String streamContents: [ :out |
		  rows do: [ :y |
			  out
				  << escape;
				  << '[';
				  << (y + 1) printString;
				  << 'H'.
			  30 timesRepeat: [
				  out
					  << escape;
					  << '[0;';
					  << (random nextInteger: 9) printString;
					  << ';38;5;';
					  << (random nextInteger: 255) printString;
					  << ';48;5;';
					  << (random nextInteger: 255) printString;
					  << 'm';
					  << ({
							   'word'.
							   ' '.
							   'g_|'.
							   'e' , (Character codePoint: 16r301) asString.
							   (Character codePoint: 16r4E2D) asString.
							   (Character codePoint: 16r2502) asString.
							   (Character codePoint: 16r1F468) asString.
							   (Character codePoint: 16rC9) asString } atRandom: random) ].
			  out
				  << escape;
				  << '[0m' ] ]
]

{ #category : 'running' }
GhosttyVTPainterTest >> setUp [

	super setUp.
	terminals := OrderedCollection new.
	painters := OrderedCollection new
]

{ #category : 'private' }
GhosttyVTPainterTest >> show: aString in: aTerminal [
	"\e stands for escape."

	aTerminal feed: (aString copyReplaceAll: '\e' with: Character escape asString).
	aTerminal updateFrame
]

{ #category : 'running' }
GhosttyVTPainterTest >> tearDown [

	painters do: [ :each | each release ].
	terminals do: [ :each | each release ].
	super tearDown.
	Smalltalk garbageCollect. "or it comes during the floods of GhosttyVTFloodTest, and counts as their gap"
]

{ #category : 'private' }
GhosttyVTPainterTest >> terminalWith: columns by: rows [
	"Wide lines are cut, not wrapped."

	| terminal |
	terminal := terminals add: (GhosttyVTTerminal columns: columns rows: rows).
	self show: '\e[?7l' in: terminal.
	^ terminal
]

{ #category : 'tests' }
GhosttyVTPainterTest >> testAnyRowsAreAsAllRows [
	"The cursor, too, is somewhere else each time."

	| random terminal painter |
	random := Random seed: 42.
	terminal := self terminalWith: 60 by: 20.
	painter := self painter.
	30 timesRepeat: [
		| rows |
		rows := (0 to: 19) select: [ :y | (random nextInteger: 4) = 1 ].
		self show: (self randomTextFor: random rows: rows) in: terminal.
		self paint: painter with: terminal.
		self assert: painter picture bits equals: (self pixelsOf: terminal) ]
]

{ #category : 'tests' }
GhosttyVTPainterTest >> testCairoThatCannotBeUsed [
	"Without the library, and with another one in its place."

	#( '/no/such/libcairo.so.2' 'libc.so.6' ) do: [ :path |
		self
			should: [ GhosttyVTFont bindCairo: path ]
			raise: GhosttyVTError
			withExceptionDo: [ :error |
				self assert: (error messageText includesSubstring: 'cairo, 1.16 or later').
				self assert: (error messageText includesSubstring: path) ] ].
	"the one that was bound still is"
	self assert: self painter cellWidth > 0
]

{ #category : 'tests' }
GhosttyVTPainterTest >> testCursorIsTakenAway [
	"No row changes when it is hidden, or when the terminal gets or loses the focus."

	| terminal painter without cell |
	terminal := self terminalWith: 20 by: 5.
	painter := self painter.
	self show: '\e[?25l\e[2;3H' in: terminal.
	self paint: painter with: terminal.
	without := painter picture bits.
	self show: '\e[?25h' in: terminal.
	self paint: painter with: terminal.
	self deny: painter picture bits equals: without.
	painter paint: terminal focused: false all: false.
	"hollow: its edge, and not its middle"
	cell := painter picture copy: (2 * painter cellWidth @ painter cellHeight extent: painter cellWidth @ painter cellHeight).
	self assert: ((cell pixelValueAt: 0 @ 0) bitAnd: 16rFFFFFF) equals: terminal cursorColor.
	self assert: ((cell pixelValueAt: cell extent // 2) bitAnd: 16rFFFFFF) equals: terminal defaultBackground.
	painter paint: terminal focused: true all: false.
	self show: '\e[?25l' in: terminal.
	self paint: painter with: terminal.
	self assert: painter picture bits equals: without
]

{ #category : 'tests' }
GhosttyVTPainterTest >> testDroppedPaintersMakeRoom [
	"More than the plugin has, and nobody releases one."

	| most |
	most := GhosttyVTPrimitives pluginInfo fifth at: 4.
	1 to: most + 10 do: [ :i | GhosttyVTPainter fontName: GhosttyVTPainter defaultFontName size: 8 + (i / 16) ].
	self assert: self livePainters <= most.
	GhosttyVTFont releaseUnused
]

{ #category : 'tests' }
GhosttyVTPainterTest >> testFontIsShared [

	| live first second |
	GhosttyVTFont releaseUnused.
	live := self livePainters.
	first := self painterOfSize: 15.
	second := self painterOfSize: 15.0.
	self assert: self livePainters equals: live + 1.
	self assert: (self fontOf: first) identicalTo: (self fontOf: second).
	first release.
	self assert: self livePainters equals: live + 1.
	second release.
	self assert: self livePainters equals: live
]

{ #category : 'tests' }
GhosttyVTPainterTest >> testFormIsKeptWhileItFits [
	"Each step of a window's corner that is dragged is another size, and a new form for each would fill old space."

	| terminal painter forms |
	terminal := self terminalWith: 80 by: 24.
	painter := self painter.
	self paint: painter with: terminal.
	forms := IdentitySet with: painter form.
	81 to: 120 do: [ :columns |
		terminal resizeColumns: columns rows: columns // 3 cellWidth: 8 cellHeight: 17.
		self show: '\e[41mred\e[K' in: terminal.
		self paint: painter with: terminal.
		self assert: painter pictureExtent equals: (painter extentFor: terminal).
		forms add: painter form ].
	self assert: forms size < 7.
	self assert: painter picture bits equals: (self pixelsOf: terminal).

	"a larger one shows what was painted, until its rows are painted again"
	painter form fill: (0 @ 0 extent: 9 @ 9) fillColor: Color green.
	terminal resizeColumns: 160 rows: 50 cellWidth: 8 cellHeight: 17.
	painter makeFormFor: terminal.
	self deny: (forms includes: painter form).
	self assert: (painter form colorAt: 8 @ 8) equals: Color green.
	terminal updateFrame.
	self paint: painter with: terminal.
	forms add: painter form.

	"what a smaller picture hid is not seen again, also before its rows are painted"
	terminal resizeColumns: 100 rows: 40 cellWidth: 8 cellHeight: 17.
	self show: '\e[0m\e[2J' in: terminal.
	self paint: painter with: terminal.
	terminal resizeColumns: 120 rows: 40 cellWidth: 8 cellHeight: 17.
	painter makeFormFor: terminal.
	self assert: (forms includes: painter form).
	self assert: ((painter picture copy: (100 * painter cellWidth @ 0 corner: painter pictureExtent)) bits allSatisfy: [ :pixel |
			 pixel = (16rFF000000 + terminal defaultBackground) ]).

	"but a much smaller one does not hold the memory"
	terminal resizeColumns: 20 rows: 5 cellWidth: 8 cellHeight: 17.
	terminal updateFrame.
	self paint: painter with: terminal.
	self deny: (forms includes: painter form)
]

{ #category : 'tests' }
GhosttyVTPainterTest >> testFormsAreUsedAgain [
	"The next painter gets the form that another has left, and nothing of its picture is seen. The garbage collector takes it all the same."

	| terminal small painter bits left |
	Smalltalk garbageCollect.
	left := [ (GhosttyVTPainter classVarNamed: 'Spares') count: [ :each | (each value at: 1) notNil ] ].
	self assert: left value equals: 0.
	terminal := self terminalWith: 80 by: 24.
	self show: '\e[42m\e[2J' in: terminal.
	painter := self painter.
	self paint: painter with: terminal.
	bits := painter form bits.
	painter
		release;
		release.
	self assert: left value equals: 1.
	small := self terminalWith: 60 by: 20.
	small updateFrame.
	painter := self painter.
	painter makeFormFor: small.
	self assert: painter form bits identicalTo: bits.
	self assert: left value equals: 0.
	self assert: (painter picture bits allSatisfy: [ :pixel | pixel = (16rFF000000 + small defaultBackground) ]).
	bits := nil.
	painter release.
	Smalltalk garbageCollect.
	self assert: left value equals: 0
]

{ #category : 'tests' }
GhosttyVTPainterTest >> testFrameThatAnotherHasTaken [

	| terminal painter |
	terminal := self terminalWith: 20 by: 5.
	painter := self painter.
	self paint: painter with: terminal.
	"the cursor is elsewhere before and after, because its rows are painted in any case"
	self show: '\e[2;1Hone\e[5;1H' in: terminal.
	self show: '\e[4;1Htwo\e[5;1H' in: terminal.
	self paint: painter with: terminal.
	self assert: painter picture bits equals: (self pixelsOf: terminal)
]

{ #category : 'tests' }
GhosttyVTPainterTest >> testImageStartedAgain [
	"Nothing of the plugin is left then, and the form may be compressed."

	| terminal painter font old |
	terminal := self terminalWith: 20 by: 5.
	painter := self painterOfSize: 17.
	self show: 'before' in: terminal.
	self paint: painter with: terminal.
	font := self fontOf: painter.
	old := font handle.
	{ painter. font } do: [ :each | each instVarNamed: 'imageSession' put: nil ].
	painter form hibernate.
	painter paint: terminal focused: true all: false.
	"the old one is not even tried: its number can be that of another font now"
	self deny: font handle equals: old.
	GhosttyVTPrimitives primRelease: old.
	self assert: painter picture bits equals: ((self painterOfSize: 17)
			 paint: terminal focused: true all: true;
			 picture) bits
]

{ #category : 'tests' }
GhosttyVTPainterTest >> testLargeScreenTakesSeveralTurns [
	"Each cell with a color, a style and accents. The limit is for the best of three, on a machine with other work; a turn ends some 5 ms after its time is over."

	| terminal painter longest runs turns |
	terminal := self terminalWith: 400 by: 100.
	self
		show: (String streamContents: [ :out |
				 1 to: 40000 do: [ :i |
					 i \\ 400 = 1 ifTrue: [
						 out
							 << '\e[';
							 << (i // 400 + 1) printString;
							 << 'H' ].
					 out
						 << '\e[1;4;38;5;';
						 << (i \\ 256) printString;
						 << 'me' ] ])
		in: terminal.
	runs := 0.
	[
	runs := runs + 1.
	longest := 0.
	turns := 0.
	painter ifNotNil: [ painter release ]. "the next one gets its form, as in use: to make so large a one takes long"
	painter := self painter.
	[
	| start |
	start := Time microsecondClockValue.
	painter paint: terminal focused: true all: false.
	longest := longest max: Time microsecondClockValue - start.
	turns := turns + 1.
	painter hasRowsLeft ] whileTrue.
	longest < 25000 or: [ runs = 3 ] ] whileFalse.
	GhosttyVTFloodTest measurements add: 'painting 400 x 100: ' , turns printString , ' turns, the longest ' , (longest / 1000.0 printShowingDecimalPlaces: 1) , ' ms'.
	self assert: turns > 1.
	self assert: longest < 25000.
	"at once, or by the row"
	self assert: painter picture bits equals: (self pixelsOf: terminal)
]

{ #category : 'tests' }
GhosttyVTPainterTest >> testMoreFontsThanThePluginHas [

	| most |
	GhosttyVTFont releaseUnused.
	most := (GhosttyVTPrimitives pluginInfo fifth at: 4) - self livePainters.
	1 to: most do: [ :i | self painterOfSize: 8 + (i / 16) ].
	self
		should: [ self painterOfSize: 30 ]
		raise: GhosttyVTError
		withExceptionDo: [ :error | self assert: error reason equals: #'resource limit exceeded' ].
	painters removeFirst release.
	self assert: (self painterOfSize: 30) cellWidth > 8
]

{ #category : 'tests' }
GhosttyVTPainterTest >> testRefusedArgumentIsAnErrorOnce [
	"After an error the painter waits for the next change, and then paints all."

	| terminal painter clusters tries font |
	terminal := self terminalWith: 20 by: 5.
	painter := self painter.
	self paint: painter with: terminal.
	font := self fontOf: painter.
	tries := OrderedCollection with: font handle.
	self show: 'one' in: terminal.
	clusters := terminal instVarNamed: 'clusters'.
	terminal instVarNamed: 'clusters' put: (Array new: 5 withAll: (ByteArray new: 9 withAll: 7)).
	self
		should: [ painter paint: terminal focused: true all: false ]
		raise: GhosttyVTError
		withExceptionDo: [ :error | self assert: error operation equals: 'primitivePainterPaint' ].
	tries add: font handle.
	self assert: tries asSet size equals: 2. "one retry, with a new handle"
	self deny: painter hasRowsLeft.
	self assert: (painter paint: terminal focused: true all: false) isNil.
	terminal instVarNamed: 'clusters' put: clusters.
	self show: '\e[4;1Hfour' in: terminal.
	self assert: (painter paint: terminal focused: true all: false) equals: (0 @ 0 extent: painter pictureExtent).
	self assert: painter picture bits equals: (self pixelsOf: terminal)
]

{ #category : 'tests' }
GhosttyVTPainterTest >> testResizedBetweenTheCalls [
	"By another process, after the painter has seen the size, and to one for which its form is too small."

	| terminal painter |
	terminal := self terminalWith: 200 by: 60.
	self show: 'before' in: terminal.
	painter := painters add: (GhosttyVTInterruptedPainter interruption: [ :call |
			            call = 1 ifTrue: [ terminal resizeColumns: 20 rows: 400 cellWidth: 8 cellHeight: 17 ] ]).
	painter paint: terminal focused: true all: false.
	self assert: painter pictureExtent equals: (painter extentFor: terminal).
	terminal updateFrame.
	self paint: painter with: terminal.
	self assert: painter picture bits equals: (self pixelsOf: terminal)
]

{ #category : 'tests' }
GhosttyVTPainterTest >> testResizedBetweenTheTurns [

	| terminal painter |
	terminal := self terminalWith: 400 by: 100.
	self show: (self randomTextFor: (Random seed: 7) rows: (0 to: 99)) in: terminal.
	painter := painters add: (GhosttyVTOneCallPainter fontName: GhosttyVTPainter defaultFontName size: 14).
	{ 400 @ 90. 30 @ 90. 30 @ 5. 400 @ 100 } do: [ :size |
		painter paint: terminal focused: true all: true.
		self assert: painter hasRowsLeft equals: terminal rows > 5. "five short rows are one call"
		terminal resizeColumns: size x rows: size y cellWidth: 8 cellHeight: 17.
		"with and without a frame of the new size"
		size x = 400 ifTrue: [ terminal updateFrame ].
		painter paint: terminal focused: true all: false.
		terminal updateFrame.
		self paint: painter with: terminal.
		self assert: painter pictureExtent equals: (painter extentFor: terminal).
		self assert: painter picture bits equals: (self pixelsOf: terminal) ]
]

{ #category : 'tests' }
GhosttyVTPainterTest >> testSameLetterInTwoCells [

	| terminal painter cell |
	terminal := self terminalWith: 20 by: 3.
	self show: '\e[?25l\e[2;4Hg g\e[3;9Hg' in: terminal.
	painter := self painter.
	self paint: painter with: terminal.
	cell := [ :x :y | (painter form copy: (x * painter cellWidth @ (y * painter cellHeight) extent: painter cellWidth @ painter cellHeight)) bits ].
	self assert: (cell value: 3 value: 1) equals: (cell value: 5 value: 1).
	self assert: (cell value: 3 value: 1) equals: (cell value: 8 value: 2).
	self deny: (cell value: 3 value: 1) equals: (cell value: 4 value: 1)
]

{ #category : 'tests' }
GhosttyVTPainterTest >> testStoppedBetweenTheCalls [
	"The user interrupt can find the process in the middle of a turn, and closing the debugger terminates it. The program may print nothing more."

	| terminal painter process |
	terminal := self terminalWith: 200 by: 60.
	self show: '\e[41mred\e[60;1Hend' in: terminal.
	painter := painters add: (GhosttyVTInterruptedPainter interruption: [ :call | call = 2 ifTrue: [ Processor activeProcess suspend ] ]).
	process := [ [ painter paint: terminal focused: true all: false. painter hasRowsLeft ] whileTrue ] forkAt: Processor activePriority + 1.
	self assert: process isSuspended.
	process terminate.
	self assert: painter hasRowsLeft.
	self paint: painter with: terminal.
	self assert: painter picture bits equals: (self pixelsOf: terminal)
]

{ #category : 'tests' }
GhosttyVTPainterTest >> testStaleHandleIsRenewed [
	"All that share the font go on."

	| terminal painter other |
	terminal := self terminalWith: 20 by: 5.
	painter := self painter.
	other := self painter.
	self paint: painter with: terminal.
	self paint: other with: terminal.
	self show: 'text' in: terminal.
	GhosttyVTPrimitives primRelease: (self fontOf: painter) handle.
	self paint: painter with: terminal.
	self paint: other with: terminal.
	self assert: painter picture bits equals: (self pixelsOf: terminal).
	self assert: other picture bits equals: painter picture bits
]
