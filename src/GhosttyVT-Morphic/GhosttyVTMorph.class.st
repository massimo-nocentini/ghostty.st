"
A terminal in the Pharo world. Try

	GhosttyVTMorph open
	GhosttyVTMorph openOn: #( '/usr/bin/vim' )

Keys go to the program, with these exceptions: Shift-PageUp and Shift-PageDown scroll back, Ctrl-Shift-V pastes, and Alt-., Ctrl-. and Cmd-. are Pharo's user interrupt.
The size in columns and rows follows the size of the window.

Output is painted in the user interface process, by one terminal after the other: after painting, all of them leave that process alone for as long as it took (#paintSoon:). A large screen is painted in several such turns. A terminal whose painting is stuck in a debugger does not hold up the others.
"
Class {
	#name : 'GhosttyVTMorph',
	#superclass : 'Morph',
	#instVars : [
		'session',
		'painter',
		'focused',
		'heldSince',
		'titleChanges',
		'bells',
		'pressedButton',
		'ended',
		'refreshPending',
		'isPainting',
		'isOpening',
		'shownBackground'
	],
	#classVars : [
		'PaintProcess',
		'PaintQueue',
		'PaintSession',
		'RestEnd'
	],
	#category : 'GhosttyVT-Morphic',
	#package : 'GhosttyVT-Morphic'
}

{ #category : 'class initialization' }
GhosttyVTMorph class >> initialize [

	PaintQueue := OrderedCollection new.
	RestEnd := 0
]

{ #category : 'painting' }
GhosttyVTMorph class >> addRestFrom: start [
	"The user interface process has painted since start, in microseconds: rest as long, but not over a second."

	| now |
	now := Time microsecondClockValue.
	RestEnd := now + (self restLeft * 1000 + (now - start) min: 1000000)
]

{ #category : 'instance creation' }
GhosttyVTMorph class >> open [

	<script>
	^ self openOn: { GhosttyVTSession defaultShell }
]

{ #category : 'instance creation' }
GhosttyVTMorph class >> openOn: aCollection [
	"aCollection holds the absolute path of a program, then its arguments."

	^ (self run: aCollection columns: 80 rows: 24) openInWindow
]

{ #category : 'painting' }
GhosttyVTMorph class >> paintNext [
	"In the user interface process: refresh the terminal that waits longest."

	| morph |
	morph := GhosttyVTSession uninterrupted: [ PaintQueue ifNotEmpty: [ PaintQueue removeFirst ] ifEmpty: [ nil ] ].
	morph ifNotNil: [ morph refreshAsRequested ]
]

{ #category : 'painting' }
GhosttyVTMorph class >> paintQueued [
	"Have the terminals of the queue painted, with a rest after each."

	| painted rest |
	[ PaintQueue isEmpty ] whileFalse: [
		[ (rest := self restLeft) > 0 ] whileTrue: [ (Delay forMilliseconds: rest) wait ].
		painted := Semaphore new.
		self currentWorld defer: [ [ self paintNext ] ensure: [ painted signal ] ].
		"an error, or the user interrupt, may have left that in a debugger: then go on in the new user interface process"
		painted waitTimeoutMilliseconds: 1000 ]
]

{ #category : 'painting' }
GhosttyVTMorph class >> paintSoon: aMorph [
	"Sent by the processes of the sessions. A flooding program asks all the time: without the rest, painting would fill the user interface process."

	GhosttyVTSession uninterrupted: [
		PaintSession == Smalltalk session ifFalse: [ "what an earlier run of the image left"
			PaintSession := Smalltalk session.
			PaintQueue := OrderedCollection new ].
		PaintQueue addLast: aMorph.
		(PaintProcess isNil or: [ PaintProcess isTerminated ]) ifTrue: [ "above the user interrupt, which never finds it"
			PaintProcess := [ self paintQueued ] forkAt: Processor highIOPriority named: 'GhosttyVT painting' ] ]
]

{ #category : 'painting' }
GhosttyVTMorph class >> restLeft [
	"In milliseconds."

	| rest |
	rest := RestEnd - Time microsecondClockValue.
	rest > 1000000 ifTrue: [ "the clock was set back"
		RestEnd := 0 ].
	^ (rest between: 1 and: 1000000)
		  ifTrue: [ rest + 999 // 1000 ]
		  ifFalse: [ 0 ]
]

{ #category : 'instance creation' }
GhosttyVTMorph class >> run: aCollection columns: columns rows: rows [

	^ self new run: aCollection columns: columns rows: rows fontName: GhosttyVTPainter defaultFontName size: 14
]

{ #category : 'instance creation' }
GhosttyVTMorph class >> terminalMenuOn: aBuilder [

	<worldMenu>
	(aBuilder item: #GhosttyTerminal)
		parent: #Tools;
		label: 'Terminal (Ghostty)';
		action: [ self open ]
]

{ #category : 'events - private' }
GhosttyVTMorph >> bytesForKey: anEvent [
	"The input a key-down stands for, or nil when it produces text, which comes as an event of its own."

	| scanCode modifiers codePoint text plain |
	scanCode := anEvent scanCode ifNil: [ 0 ].
	plain := (anEvent controlKeyPressed or: [ anEvent altKeyPressed ]) not.
	(GhosttyVTKeyMap isFunctional: scanCode) ifFalse: [
		(plain or: [ self isAltGrPressed ]) ifTrue: [ ^ nil ] ].
	modifiers := self modifiersOf: anEvent.
	codePoint := anEvent keyValue ifNil: [ 0 ].
	(codePoint between: 32 and: 126) ifFalse: [ codePoint := 0 ].
	text := codePoint = 0
		        ifTrue: [ '' ]
		        ifFalse: [
			        | character |
			        character := (Character value: codePoint) asString.
			        anEvent shiftPressed ifTrue: [ character asUppercase ] ifFalse: [ character ] ].
	(GhosttyVTKeyMap isFunctional: scanCode) ifTrue: [
		text := ''.
		codePoint := 0 ].
	^ session terminal
		  encodeKey: (GhosttyVTKeyMap keyForScanCode: scanCode)
		  modifiers: modifiers
		  text: text
		  unshifted: codePoint
]

{ #category : 'accessing' }
GhosttyVTMorph >> close [
	"End the program and free the C memory."

	self stopStepping.
	session ifNotNil: [ session close ].
	isPainting ifFalse: [ self releasePainter ] "else #refresh does it"
]

{ #category : 'geometry' }
GhosttyVTMorph >> columnsAndRowsFor: aPoint [
	"In a window too large for a terminal, some rows at the bottom stay empty."

	^ GhosttyVTTerminal largestSizeWithin: (aPoint x // painter cellWidth max: 2) @ (aPoint y // painter cellHeight max: 1)
]

{ #category : 'drawing' }
GhosttyVTMorph >> drawOn: aCanvas [

	| start form picture |
	(painter isNil or: [ session isNil or: [ session isCurrent not ] ]) ifTrue: [
		aCanvas fillRectangle: self bounds color: Color black.
		aCanvas drawString: 'This terminal has ended' at: self topLeft + 8 font: self theme labelFont color: Color gray.
		^ self ].
	start := Time microsecondClockValue.
	form := painter form ifNil: [ ^ aCanvas fillRectangle: self bounds color: self backgroundColor ].
	picture := self topLeft extent: (painter pictureExtent min: self extent).
	(self bounds areasOutside: picture) do: [ :margin | aCanvas fillRectangle: margin color: self backgroundColor ].
	aCanvas drawImage: form at: self topLeft sourceRect: (0 @ 0 extent: picture extent).
	self class addRestFrom: start "showing takes as long as painting"
]

{ #category : 'drawing' }
GhosttyVTMorph >> backgroundColor [

	| rgb |
	rgb := session terminal defaultBackground.
	^ Color
		  r: ((rgb bitShift: -16) bitAnd: 255)
		  g: ((rgb bitShift: -8) bitAnd: 255)
		  b: (rgb bitAnd: 255)
		  range: 255
]

{ #category : 'geometry' }
GhosttyVTMorph >> extent: aPoint [

	super extent: aPoint.
	self fitTerminal
]

{ #category : 'geometry' }
GhosttyVTMorph >> fitTerminal [
	"Give the terminal as many cells as fit."

	| size terminal |
	(isOpening or: [ painter isNil or: [ session isNil or: [ session isCurrent not ] ] ]) ifTrue: [ ^ self ].
	terminal := session terminal.
	size := self columnsAndRowsFor: self extent.
	size = (terminal columns @ terminal rows) ifTrue: [ ^ self ].
	session resizeColumns: size x rows: size y cellWidth: painter cellWidth cellHeight: painter cellHeight.
	painter startOver.
	self refresh
]

{ #category : 'event handling' }
GhosttyVTMorph >> handleKeyDown: anEvent [
	"Not to super: the image's shortcuts would take Ctrl-C, Ctrl-W and others from the program."

	| bytes |
	anEvent wasHandled ifTrue: [ ^ self ].
	session isRunning ifFalse: [ ^ super handleKeyDown: anEvent ].
	anEvent wasHandled: true.
	(self handleLocalKey: anEvent) ifTrue: [ ^ anEvent supressNextKeyPress: true ].
	bytes := self bytesForKey: anEvent.
	bytes ifNil: [ ^ self ].
	anEvent supressNextKeyPress: true.
	session send: bytes
]

{ #category : 'event handling' }
GhosttyVTMorph >> handleKeyUp: anEvent [

	anEvent wasHandled: true
]

{ #category : 'events - private' }
GhosttyVTMorph >> handleLocalKey: anEvent [
	"The keys of the terminal itself."

	| page |
	anEvent shiftPressed ifFalse: [ ^ false ].
	page := session terminal rows - 1.
	anEvent scanCode = 75 ifTrue: [ self scrollBy: page negated. ^ true ].
	anEvent scanCode = 78 ifTrue: [ self scrollBy: page. ^ true ].
	(anEvent controlKeyPressed and: [ anEvent scanCode = 25 ]) ifTrue: [ self paste: Clipboard clipboardText asString. ^ true ].
	^ false
]

{ #category : 'event handling' }
GhosttyVTMorph >> handlesKeyboard: anEvent [

	^ true
]

{ #category : 'event handling' }
GhosttyVTMorph >> handlesMouseDown: anEvent [

	^ true
]

{ #category : 'event handling' }
GhosttyVTMorph >> handlesMouseWheel: anEvent [

	^ true
]

{ #category : 'event handling' }
GhosttyVTMorph >> handlesTextInputEvent: anEvent [

	^ true
]

{ #category : 'stepping' }
GhosttyVTMorph >> howItEnded [
	"After the user interrupt only the process of the session has ended: the program lives until the window is closed."

	session pty checkExit ifFalse: [ ^ 'stopped' ].
	session pty signal ifNotNil: [ :number | ^ 'ended, signal ' , number printString ].
	^ session pty exitStatus
		  ifNil: [ 'ended' ]
		  ifNotNil: [ :status | 'ended, status ' , status printString ]
]

{ #category : 'initialization' }
GhosttyVTMorph >> initialize [

	super initialize.
	focused := false.
	ended := false.
	refreshPending := false.
	isPainting := false.
	isOpening := false.
	titleChanges := 0.
	bells := 0
]

{ #category : 'initialization' }
GhosttyVTMorph >> intoWorld: aWorld [
	"Also when a minimized window is restored: it takes its panes out of the world and puts them back."

	super intoWorld: aWorld.
	aWorld ifNotNil: [
		self takeFocusLater.
		self requestRefresh ]
]

{ #category : 'events - private' }
GhosttyVTMorph >> isAltGrPressed [
	"The right Alt key makes characters such as @ and # on many layouts, and Morphic events do not tell it from the left one."

	Smalltalk isInteractive ifFalse: [ ^ false ].
	^ (SDL2 modState bitAnd: 16r4200 "KMOD_MODE | KMOD_RALT") ~= 0
]

{ #category : 'event handling' }
GhosttyVTMorph >> keyboardFocusChange: aBoolean [

	super keyboardFocusChange: aBoolean.
	focused := aBoolean.
	session isRunning ifTrue: [ session send: (session terminal encodeFocus: aBoolean) ].
	self refresh
]

{ #category : 'event handling' }
GhosttyVTMorph >> keyStroke: anEvent [
	"Text made of one ASCII character."

	session type: anEvent keyCharacter asString
]

{ #category : 'events - private' }
GhosttyVTMorph >> modifiersOf: anEvent [

	| modifiers |
	modifiers := 0.
	anEvent shiftPressed ifTrue: [ modifiers := modifiers bitOr: 1 ].
	anEvent controlKeyPressed ifTrue: [ modifiers := modifiers bitOr: 2 ].
	anEvent altKeyPressed ifTrue: [ modifiers := modifiers bitOr: 4 ].
	anEvent commandKeyPressed ifTrue: [ modifiers := modifiers bitOr: 8 ].
	^ modifiers
]

{ #category : 'event handling' }
GhosttyVTMorph >> mouseDown: anEvent [

	self takeKeyboardFocus.
	pressedButton := anEvent yellowButtonPressed
		                 ifTrue: [ 2 ]
		                 ifFalse: [ anEvent blueButtonPressed ifTrue: [ 3 ] ifFalse: [ 1 ] ].
	self sendMouse: 0 button: pressedButton event: anEvent
]

{ #category : 'event handling' }
GhosttyVTMorph >> mouseMove: anEvent [

	pressedButton ifNotNil: [ self sendMouse: 2 button: pressedButton event: anEvent ]
]

{ #category : 'event handling' }
GhosttyVTMorph >> mouseUp: anEvent [

	pressedButton ifNil: [ ^ self ].
	self sendMouse: 1 button: pressedButton event: anEvent.
	pressedButton := nil
]

{ #category : 'event handling' }
GhosttyVTMorph >> mouseWheel: anEvent [
	"To the program when it follows the mouse; as arrow keys on the alternate screen, where there is nothing to scroll back to; else scroll back."

	| terminal |
	(anEvent isUp or: [ anEvent isDown ]) ifFalse: [ ^ self ].
	session isRunning ifFalse: [ ^ self ].
	terminal := session terminal.
	terminal isMouseTracked ifTrue: [
		^ self sendMouse: 0 button: (anEvent isUp ifTrue: [ 4 ] ifFalse: [ 5 ]) event: anEvent ].
	terminal isAlternateScreen ifTrue: [
		3 timesRepeat: [
			session send: (terminal encodeKey: (anEvent isUp ifTrue: [ 78 ] ifFalse: [ 75 ]) modifiers: 0 text: '' unshifted: 0) ].
		^ self ].
	self scrollBy: (anEvent isUp ifTrue: [ -3 ] ifFalse: [ 3 ])
]

{ #category : 'accessing' }
GhosttyVTMorph >> openInWindow [

	| window |
	window := SystemWindow labelled: 'ghostty'.
	window addMorph: self fullFrame: LayoutFrame identity.
	window announcer when: WindowClosed do: [ :announcement | self close ] for: self.
	window announcer when: WindowActivated do: [ :announcement | self takeFocusLater ] for: self.
	"The panes get their size from the window: leave room for its borders and title. The terminal keeps its size meanwhile: a program that begins may not learn of a smaller one, and it would cut off what the program printed."
	isOpening := true.
	[
	window openInWorld.
	window extent: self preferredExtent + (window extent - self extent).
	window fullBounds ] ensure: [ isOpening := false ].
	self fitTerminal.
	self takeKeyboardFocus.
	^ self
]

{ #category : 'stepping' }
GhosttyVTMorph >> paintChangesOf: terminal [
	"A frame that takes several turns is finished before the next one, so that all of the window is painted however fast the program prints."

	| area goesOn |
	goesOn := painter hasRowsLeft.
	goesOn ifFalse: [
		(self shouldWait: terminal) ifTrue: [ ^ self ].
		session updateFrame.
		session isCurrent ifFalse: [ ^ self ] ]. "closed by another process"
	area := painter paint: terminal focused: focused all: false.
	area ifNotNil: [ self invalidRect: (area translateBy: self topLeft) ].
	terminal defaultBackground = shownBackground ifFalse: [ "the margins have it too"
		shownBackground := terminal defaultBackground.
		self changed ].
	(goesOn or: [ painter hasRowsLeft ]) ifTrue: [ self requestRefresh ]. "for the rest, or for the next frame"
	session isCurrent ifTrue: [ self showEffectsOf: terminal ]
]

{ #category : 'accessing' }
GhosttyVTMorph >> painter [

	^ painter
]

{ #category : 'accessing' }
GhosttyVTMorph >> paste: aString [

	session send: (session terminal encodePaste: aString)
]

{ #category : 'geometry' }
GhosttyVTMorph >> preferredExtent [

	^ 80 * painter cellWidth @ (24 * painter cellHeight)
]

{ #category : 'stepping' }
GhosttyVTMorph >> refresh [
	"Paint what changed since the last time. Not while another process is at it: an error, or the user interrupt, may have left that in a debugger, and each output would open one more."

	(painter isNil or: [ session isNil or: [ session isCurrent not or: [ isPainting ] ] ]) ifTrue: [ ^ self ].
	isPainting := true. "no other process runs between the test and this"
	[ [ self paintChangesOf: session terminal ] ifCurtailed: [ "by an error or by closing the debugger of a user interrupt, after some rows were painted and before they are shown"
		self changed ] ] ensure: [
		isPainting := false.
		session isCurrent ifFalse: [ self releasePainter ] ]
]

{ #category : 'stepping' }
GhosttyVTMorph >> refreshAsRequested [

	| start |
	refreshPending := false. "what comes from now on needs another one"
	start := Time microsecondClockValue.
	self refresh.
	self class addRestFrom: start
]

{ #category : 'private' }
GhosttyVTMorph >> releasePainter [

	painter ifNotNil: [ painter release ].
	painter := nil
]

{ #category : 'stepping' }
GhosttyVTMorph >> requestRefresh [
	"Sent by the session's process: paint in the UI process, once for all the output that comes until then."

	refreshPending ifTrue: [ ^ self ].
	self isInWorld ifFalse: [ ^ self ].
	refreshPending := true.
	self class paintSoon: self
]

{ #category : 'initialization' }
GhosttyVTMorph >> run: aCollection columns: columns rows: rows fontName: aString size: aNumber [

	[
	| size |
	painter := GhosttyVTPainter fontName: aString size: aNumber.
	size := GhosttyVTTerminal largestSizeWithin: columns @ rows.
	session := GhosttyVTSession new
		           run: aCollection
		           environment: GhosttyVTPty defaultEnvironment
		           columns: size x
		           rows: size y
		           cellWidth: painter cellWidth
		           cellHeight: painter cellHeight.
	self refresh.
	super extent: (painter extentFor: session terminal).
	session onOutput: [ self requestRefresh ] ] ifCurtailed: [ self close ]
]

{ #category : 'event handling' }
GhosttyVTMorph >> scrollBy: lines [

	session terminal scrollBy: lines.
	self refresh
]

{ #category : 'events - private' }
GhosttyVTMorph >> sendMouse: action button: button event: anEvent [

	session isRunning ifFalse: [ ^ self ].
	session terminal isMouseTracked ifFalse: [ ^ self ].
	session send: (session terminal
			 encodeMouse: action
			 button: button
			 modifiers: (self modifiersOf: anEvent)
			 pressed: action ~= 1
			 at: anEvent position - self topLeft)
]

{ #category : 'accessing' }
GhosttyVTMorph >> session [

	^ session
]

{ #category : 'stepping' }
GhosttyVTMorph >> shouldWait: terminal [
	"While the program holds the screen (mode 2026), but not for more than a second."

	terminal isHeld ifFalse: [
		heldSince := nil.
		^ false ].
	heldSince ifNil: [ heldSince := Time millisecondClockValue ].
	^ (Time millisecondsSince: heldSince) < 1000
]

{ #category : 'stepping' }
GhosttyVTMorph >> showEffectsOf: terminal [

	terminal titleChanges = titleChanges ifFalse: [
		titleChanges := terminal titleChanges.
		self showTitle: terminal title ].
	terminal bells = bells ifFalse: [
		bells := terminal bells.
		self flash ].
	(ended or: [ session isRunning ]) ifFalse: [
		ended := true.
		self showTitle: 'ghostty (' , self howItEnded , ')' ]
]

{ #category : 'stepping' }
GhosttyVTMorph >> showTitle: aString [

	self window ifNotNil: [ :window | window setLabel: (aString ifEmpty: [ 'ghostty' ]) ]
]

{ #category : 'stepping' }
GhosttyVTMorph >> step [

	self refresh
]

{ #category : 'stepping' }
GhosttyVTMorph >> stepTime [
	"Output asks for its own refresh; stepping only ends a screen hold that lasts too long."

	^ 500
]

{ #category : 'event handling' }
GhosttyVTMorph >> takeFocusLater [
	"After the window has finished moving the keyboard focus itself."

	self currentWorld defer: [
		(self isInWorld and: [ self window isNil or: [ self window isActive ] ]) ifTrue: [
			self takeKeyboardFocus.
			self refresh ] ]
]

{ #category : 'event handling' }
GhosttyVTMorph >> textInput: anEvent [
	"Text the window system composed: other characters, dead keys, input methods."

	session type: anEvent text
]

{ #category : 'stepping' }
GhosttyVTMorph >> wantsSteps [

	^ true
]
