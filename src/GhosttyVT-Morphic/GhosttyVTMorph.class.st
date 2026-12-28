"
A terminal in the Pharo world. Try

	GhosttyVTMorph open
	GhosttyVTMorph openOn: #( '/usr/bin/vim' )

Keys go to the program, with these exceptions: Shift-PageUp and Shift-PageDown scroll back, and Ctrl-Shift-V pastes.
The size in columns and rows follows the size of the window.
"
Class {
	#name : 'GhosttyVTMorph',
	#superclass : 'Morph',
	#instVars : [
		'session',
		'painter',
		'focused',
		'repaint',
		'form',
		'heldSince',
		'titleChanges',
		'bells',
		'pressedButton',
		'ended',
		'refreshPending'
	],
	#category : 'GhosttyVT-Morphic',
	#package : 'GhosttyVT-Morphic'
}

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
	form := nil.
	session ifNotNil: [ session close ].
	painter ifNotNil: [ painter release ].
	painter := nil
]

{ #category : 'geometry' }
GhosttyVTMorph >> columnsAndRowsFor: aPoint [

	^ (aPoint x // painter cellWidth max: 2) @ (aPoint y // painter cellHeight max: 1)
]

{ #category : 'drawing' }
GhosttyVTMorph >> drawOn: aCanvas [

	(painter isNil or: [ session isNil or: [ session isCurrent not or: [ form isNil ] ] ]) ifTrue: [
		aCanvas fillRectangle: self bounds color: Color black.
		aCanvas drawString: 'This terminal has ended' at: self topLeft + 8 font: self theme labelFont color: Color gray.
		^ self ].
	aCanvas fillRectangle: self bounds color: self backgroundColor.
	aCanvas drawImage: form at: self topLeft sourceRect: (0 @ 0 extent: (painter extentFor: session terminal))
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
	(painter isNil or: [ session isNil or: [ session isCurrent not ] ]) ifTrue: [ ^ self ].
	terminal := session terminal.
	size := self columnsAndRowsFor: self extent.
	size = (terminal columns @ terminal rows) ifTrue: [ ^ self ].
	session resizeColumns: size x rows: size y cellWidth: painter cellWidth cellHeight: painter cellHeight.
	self newSurface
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

{ #category : 'initialization' }
GhosttyVTMorph >> initialize [

	super initialize.
	focused := false.
	repaint := true.
	ended := false.
	refreshPending := false.
	titleChanges := 0.
	bells := 0
]

{ #category : 'initialization' }
GhosttyVTMorph >> intoWorld: aWorld [
	"Also when a minimized window is restored: it takes its panes out of the world and puts them back."

	super intoWorld: aWorld.
	aWorld ifNotNil: [ self takeFocusLater ]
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

{ #category : 'private' }
GhosttyVTMorph >> newSurface [

	painter setSurfaceExtent: (painter extentFor: session terminal).
	form := painter form.
	repaint := true.
	self refresh
]

{ #category : 'accessing' }
GhosttyVTMorph >> openInWindow [

	| window |
	window := SystemWindow labelled: 'Terminal'.
	window addMorph: self fullFrame: LayoutFrame identity.
	window announcer when: WindowClosed do: [ :announcement | self close ] for: self.
	window announcer when: WindowActivated do: [ :announcement | self takeFocusLater ] for: self.
	"the panes get their size from the window: leave room for its borders and title"
	window openInWorld.
	window extent: self preferredExtent + (window extent - self extent).
	self takeKeyboardFocus.
	^ self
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
	"Paint what changed since the last time."

	| area terminal |
	(painter isNil or: [ session isNil or: [ session isCurrent not ] ]) ifTrue: [ ^ self ].
	terminal := session terminal.
	(self shouldWait: terminal) ifTrue: [ ^ self ].
	session updateFrame.
	area := painter paint: terminal focused: focused all: repaint.
	repaint := false.
	area ifNotNil: [ self invalidRect: (area translateBy: self topLeft) ].
	self showEffectsOf: terminal
]

{ #category : 'stepping' }
GhosttyVTMorph >> requestRefresh [
	"Sent by the session's process: paint in the UI process, once for all the output that comes until then."

	refreshPending ifTrue: [ ^ self ].
	self isInWorld ifFalse: [ ^ self ].
	refreshPending := true.
	self world defer: [
		refreshPending := false.
		self refresh ]
]

{ #category : 'initialization' }
GhosttyVTMorph >> run: aCollection columns: columns rows: rows fontName: aString size: aNumber [

	painter := GhosttyVTPainter fontName: aString size: aNumber.
	session := GhosttyVTSession new
		           run: aCollection
		           environment: GhosttyVTPty defaultEnvironment
		           columns: columns
		           rows: rows
		           cellWidth: painter cellWidth
		           cellHeight: painter cellHeight.
	self newSurface.
	super extent: (painter extentFor: session terminal).
	session onOutput: [ self requestRefresh ]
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
		self showTitle: 'Terminal (ended' , (session pty signal
				 ifNil: [ ', status ' , session pty exitStatus printString ]
				 ifNotNil: [ :number | ', signal ' , number printString ]) , ')' ]
]

{ #category : 'stepping' }
GhosttyVTMorph >> showTitle: aString [

	self window ifNotNil: [ :window | window setLabel: (aString ifEmpty: [ 'Terminal' ]) ]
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
