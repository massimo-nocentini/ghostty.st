"
Paints the rows of a GhosttyVTTerminal into a Form, through the GhosttyPlugin, which draws with cairo.

The Form keeps its content, so only the rows that changed are painted again. #paint:focused:all: stops after some milliseconds, whatever is on the screen, so that a large one does not hold the user interface process. While #hasRowsLeft, send it again.

    painter := GhosttyVTPainter fontName: 'DejaVu Sans Mono' size: 14.
    terminal updateFrame.
    [ painter paint: terminal focused: true all: false. painter hasRowsLeft ] whileTrue.
    painter picture
"
Class {
	#name : 'GhosttyVTPainter',
	#superclass : 'Object',
	#instVars : [
		'font',
		'form',
		'pictureExtent',
		'frameNumber',
		'rowsLeft',
		'countLeft',
		'nextRow',
		'cursor',
		'isBroken',
		'imageSession'
	],
	#classVars : [
		'Spares'
	],
	#category : 'GhosttyVT-Morphic',
	#package : 'GhosttyVT-Morphic'
}

{ #category : 'private' }
GhosttyVTPainter class >> cellsAtOnce [
	"What one call of the plugin paints, but at least a row. It takes about 0.5 ms, and 5 when each cell holds many accents."

	^ 960
]

{ #category : 'accessing' }
GhosttyVTPainter class >> defaultFontName [
	"One that the system has."

	^ OSPlatform current isMacOS ifTrue: [ 'Menlo' ] ifFalse: [ 'DejaVu Sans Mono' ]
]

{ #category : 'instance creation' }
GhosttyVTPainter class >> fontName: aString size: aNumber [

	^ self new setFontName: aString size: aNumber
]

{ #category : 'private' }
GhosttyVTPainter class >> formThatHolds: extent [
	"One that another painter has left, or a new one. In steps of 240 pixels, because the corner of a window is dragged in many small ones."

	| spare bits |
	GhosttyVTSession uninterrupted: [
		Spares := Spares select: [ :each | (each value at: 1) notNil ].
		spare := (Spares select: [ :each | extent <= each key and: [ (self is: each key muchLargerThan: extent) not ] ]) detectMin: [ :each | each key x * each key y ].
		spare ifNotNil: [
			Spares remove: spare.
			bits := spare value at: 1 ] ].
	^ bits
		  ifNil: [ Form extent: (extent roundUpTo: 240) depth: 32 ]
		  ifNotNil: [ Form extent: spare key depth: 32 bits: bits ]
]

{ #category : 'class initialization' }
GhosttyVTPainter class >> initialize [

	Spares := OrderedCollection new
]

{ #category : 'private' }
GhosttyVTPainter class >> is: anExtent muchLargerThan: another [

	^ anExtent x * anExtent y > (4 * another x * another y)
]

{ #category : 'private' }
GhosttyVTPainter class >> leaveForm: aForm [
	"The pixels are megabytes in old space, and what is dropped there stays until the image stops for some 0.2 s to collect all its garbage, which comes the sooner the more is dropped. So the next painter takes them again. The list is weak: it keeps nothing from the collector."

	aForm unhibernate.
	GhosttyVTSession uninterrupted: [
		Spares addFirst: aForm extent -> (WeakArray with: aForm bits).
		Spares size > 8 ifTrue: [ Spares removeLast ] ]
]

{ #category : 'private' }
GhosttyVTPainter class >> turnMicroseconds [
	"After this time no other call is made. A window of 120 x 40 is usually painted in a third of it."

	^ 8000
]

{ #category : 'accessing' }
GhosttyVTPainter >> cellHeight [

	^ font cellHeight
]

{ #category : 'accessing' }
GhosttyVTPainter >> cellWidth [

	^ font cellWidth
]

{ #category : 'private' }
GhosttyVTPainter >> cursorOf: terminal focused: focused [
	"As primitivePainterPaint wants it: column, row, look (0 when hidden, 1 to 4 for bar, block, underline and hollow) and color."

	terminal isCursorVisible ifFalse: [ ^ WordArray new: 4 ].
	^ WordArray
		  with: terminal cursorColumn
		  with: terminal cursorRow
		  with: (focused ifTrue: [ #( bar block underline hollow ) indexOf: terminal cursorStyle ] ifFalse: [ 4 ])
		  with: terminal cursorColor
]

{ #category : 'accessing' }
GhosttyVTPainter >> extentFor: terminal [

	^ terminal columns * self cellWidth @ (terminal rows * self cellHeight)
]

{ #category : 'accessing' }
GhosttyVTPainter >> form [
	"With all that was painted, at its top left: see #pictureExtent. It may be larger. nil before that."

	^ form
]

{ #category : 'testing' }
GhosttyVTPainter >> hasRowsLeft [
	"True when #paint:focused:all: has stopped before the end."

	^ countLeft > 0
]

{ #category : 'initialization' }
GhosttyVTPainter >> initialize [

	super initialize.
	countLeft := 0.
	isBroken := false
]

{ #category : 'private' }
GhosttyVTPainter >> leaveAllRowsOf: terminal [

	rowsLeft := ByteArray new: terminal rows withAll: 1.
	nextRow := 0.
	countLeft := terminal rows
]

{ #category : 'private' }
GhosttyVTPainter >> leaveRow: y [

	(rowsLeft at: y + 1 ifAbsent: [ 1 ]) = 1 ifTrue: [ ^ self ].
	rowsLeft at: y + 1 put: 1.
	countLeft := countLeft + 1
]

{ #category : 'private' }
GhosttyVTPainter >> makeFormFor: terminal [
	"When the picture has another size, or the image was started again. The form keeps what it shows until its rows are painted. It stays while the picture fits, unless that has become much smaller."

	| extent shown |
	extent := self extentFor: terminal.
	(pictureExtent = extent and: [ imageSession == Smalltalk session ]) ifTrue: [ ^ self ].
	shown := pictureExtent ifNil: [ 0 @ 0 ].
	(form isNil or: [ (extent <= form extent) not or: [ self class is: form extent muchLargerThan: extent ] ]) ifTrue: [
		| old |
		old := form.
		form := self class formThatHolds: extent.
		old ifNotNil: [
			old displayOn: form at: 0 @ 0 rule: Form over.
			self class leaveForm: old ] ].
	((0 @ 0 extent: extent) areasOutside: (0 @ 0 extent: shown)) do: [ :area |
		form fill: area fillColor: (Color colorFromPixelValue: 16rFF000000 + terminal defaultBackground depth: 32) ].
	cursor := WordArray new: 4.
	self leaveAllRowsOf: terminal.
	imageSession := Smalltalk session.
	pictureExtent := extent
]

{ #category : 'private' }
GhosttyVTPainter >> noteChangesOf: terminal focused: focused all: all [
	"Add the rows that have changed to those that are left. The user interrupt can stop the process anywhere in here, and closing the debugger terminates it: so what says that a change was noted comes after the rows."

	| number new |
	font handle. "in an image that was started again its cells may have another size"
	number := terminal frameNumber.
	self makeFormFor: terminal.
	(all or: [ frameNumber isNil or: [ (number between: frameNumber and: frameNumber + 1) not ] ])
		ifTrue: [ self leaveAllRowsOf: terminal ]
		ifFalse: [ number = frameNumber ifFalse: [ terminal dirtyRowsDo: [ :y | self leaveRow: y ] ] ].
	new := self cursorOf: terminal focused: focused.
	new = cursor ifFalse: [ "it was painted over a row that may not have changed"
		{ cursor. new } do: [ :each |
			((each at: 3) > 0 and: [ (each at: 2) < terminal rows ]) ifTrue: [ self leaveRow: (each at: 2) ] ].
		cursor := new ].
	(isBroken and: [ countLeft > 0 ]) ifTrue: [
		self leaveAllRowsOf: terminal.
		isBroken := false ].
	frameNumber := number
]

{ #category : 'painting' }
GhosttyVTPainter >> paint: terminal focused: focused all: all [
	"Paint what changed in the last frame and what earlier turns have left, for as long as a turn may take. Answer the rectangle of the form to show again, or nil."

	| start area hasFailed |
	start := Time microsecondClockValue.
	hasFailed := false.
	[
	self noteChangesOf: terminal focused: focused all: all.
	[ self hasRowsLeft and: [ area isNil or: [ Time microsecondClockValue - start < self class turnMicroseconds ] ] ] whileTrue: [
		| handle painted |
		handle := font handle.
		painted := [ self paintSomeRowsOf: terminal with: handle ] on: GhosttyVTError do: [ :error |
			           hasFailed ifTrue: [ error pass ].
			           error return: nil ].
		painted
			ifNil: [ "a stale handle, a font in error, or another process has changed the size of the terminal: once more, with all that made anew"
				hasFailed := true.
				font renew: handle.
				self noteChangesOf: terminal focused: focused all: false ]
			ifNotNil: [ area := area ifNil: [ painted ] ifNotNil: [ area merge: painted ] ] ] ] on: Error do: [ :error | "the next change paints all: without one it would only come again"
		countLeft := 0.
		isBroken := true.
		error pass ].
	^ area
]

{ #category : 'private' }
GhosttyVTPainter >> paintSomeRowsOf: terminal with: handle [
	"One call of the plugin, with the next rows that are left. Answer their rectangle."

	| rows count next clusters |
	rows := WordArray new: (self class cellsAtOnce // terminal columns max: 1).
	count := 0.
	next := rowsLeft indexOf: 1 startingAt: nextRow + 1.
	next = 0 ifTrue: [ next := rowsLeft indexOf: 1 ].
	[ next > 0 and: [ count < rows size ] ] whileTrue: [
		count := count + 1.
		rows at: count put: next - 1.
		next := rowsLeft indexOf: 1 startingAt: next + 1 ].
	clusters := terminal clustersOfRows: rows count: count.
	form unhibernate. "saving the image has compressed it"
	GhosttyVTPrimitives
		checkCairo: (GhosttyVTPrimitives
				 primPainter: handle
				 bits: form bits
				 width: form width
				 height: form height
				 grid: terminal grid
				 columns: terminal columns
				 rows: terminal rows
				 dirtyRows: rows
				 count: count
				 clusters: clusters
				 bytes: clusters size
				 cursor: cursor)
		operation: 'primitivePainterPaint'.
	1 to: count do: [ :i | rowsLeft at: (rows at: i) + 1 put: 0 ].
	countLeft := countLeft - count.
	nextRow := (rows at: count) + 1.
	^ 0 @ ((rows at: 1) * self cellHeight) corner: pictureExtent x @ (nextRow * self cellHeight)
]

{ #category : 'accessing' }
GhosttyVTPainter >> picture [
	"A copy of what was painted."

	^ form copy: (0 @ 0 extent: pictureExtent)
]

{ #category : 'accessing' }
GhosttyVTPainter >> pictureExtent [
	"The part of the form that shows the terminal."

	^ pictureExtent
]

{ #category : 'releasing' }
GhosttyVTPainter >> release [

	font releaseFor: self.
	form ifNotNil: [ :old |
		form := nil.
		self class leaveForm: old ].
	pictureExtent := nil
]

{ #category : 'initialization' }
GhosttyVTPainter >> setFontName: aString size: aNumber [

	font := GhosttyVTFont family: aString size: aNumber asFloat for: self
]

{ #category : 'painting' }
GhosttyVTPainter >> startOver [
	"Forget the rows that are left: the terminal has got another size, and its next frame changes all of them."

	countLeft := 0
]
