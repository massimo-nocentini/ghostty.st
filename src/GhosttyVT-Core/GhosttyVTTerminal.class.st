"
A libghostty-vt terminal and the image's copy of its screen.

#feed:size: gives it the output of a program and #updateFrame copies the rows that changed into `grid`, four words per cell: codepoint, foreground (0xRRGGBB), background and attributes (see helper/pgt.c). Rows and columns count from 0, as in terminals.
"
Class {
	#name : 'GhosttyVTTerminal',
	#superclass : 'Object',
	#instVars : [
		'handle',
		'columns',
		'rows',
		'cellWidth',
		'cellHeight',
		'header',
		'grid',
		'dirtyRows',
		'clusterBytes',
		'clusters',
		'buffer'
	],
	#category : 'GhosttyVT-Core',
	#package : 'GhosttyVT-Core'
}

{ #category : 'instance creation' }
GhosttyVTTerminal class >> columns: columns rows: rows [

	^ self columns: columns rows: rows cellWidth: 8 cellHeight: 16
]

{ #category : 'instance creation' }
GhosttyVTTerminal class >> columns: columns rows: rows cellWidth: width cellHeight: height [

	^ self new setColumns: columns rows: rows cellWidth: width cellHeight: height
]

{ #category : 'accessing' }
GhosttyVTTerminal >> attributesAtColumn: x row: y [

	^ grid at: y * columns + x * 4 + 4
]

{ #category : 'accessing' }
GhosttyVTTerminal >> backgroundAtColumn: x row: y [

	^ grid at: y * columns + x * 4 + 3
]

{ #category : 'accessing' }
GhosttyVTTerminal >> bells [

	^ header at: 14
]

{ #category : 'private' }
GhosttyVTTerminal >> bufferSized: size [

	buffer size < size ifTrue: [ buffer := ByteArray new: size ].
	^ buffer
]

{ #category : 'accessing' }
GhosttyVTTerminal >> codePointAtColumn: x row: y [

	^ grid at: y * columns + x * 4 + 1
]

{ #category : 'accessing' }
GhosttyVTTerminal >> columns [

	^ columns
]

{ #category : 'accessing' }
GhosttyVTTerminal >> cursorColor [
	"0xRRGGBB, the text color when the program chose none."

	| color |
	color := header at: 8.
	^ color = 16rFFFFFFFF ifTrue: [ self defaultForeground ] ifFalse: [ color ]
]

{ #category : 'accessing' }
GhosttyVTTerminal >> cursorColumn [

	^ header at: 4
]

{ #category : 'accessing' }
GhosttyVTTerminal >> cursorRow [

	^ header at: 5
]

{ #category : 'accessing' }
GhosttyVTTerminal >> cursorStyle [

	^ #( bar block underline hollow ) at: (header at: 7) + 1 ifAbsent: [ #block ]
]

{ #category : 'accessing' }
GhosttyVTTerminal >> defaultBackground [

	^ header at: 10
]

{ #category : 'accessing' }
GhosttyVTTerminal >> defaultForeground [

	^ header at: 9
]

{ #category : 'accessing' }
GhosttyVTTerminal >> dirtyRowsDo: aBlock [
	"The rows the last #updateFrame changed."

	1 to: (header at: 1) do: [ :index | aBlock value: (dirtyRows at: index) ]
]

{ #category : 'private' }
GhosttyVTTerminal >> encode: aBlock [
	"aBlock fills the buffer and answers how many bytes it wrote."

	| size |
	size := aBlock value: (self bufferSized: 256).
	^ size > 0
		  ifTrue: [ buffer copyFrom: 1 to: size ]
		  ifFalse: [ #[  ] ]
]

{ #category : 'input' }
GhosttyVTTerminal >> encodeFocus: gained [

	^ self encode: [ :bytes | self library focus: handle gained: (gained ifTrue: [ 1 ] ifFalse: [ 0 ]) into: bytes size: bytes size ]
]

{ #category : 'input' }
GhosttyVTTerminal >> encodeKey: key modifiers: modifiers text: aString unshifted: codePoint [
	"key is a GhosttyKey. Answer the bytes the program expects for it in the terminal's present modes."

	| text |
	text := aString utf8Encoded.
	^ self encode: [ :bytes |
		  self library
			  key: handle
			  action: 1
			  key: key
			  mods: modifiers
			  consumed: 0
			  text: text
			  size: text size
			  unshifted: codePoint
			  into: bytes
			  size: bytes size ]
]

{ #category : 'input' }
GhosttyVTTerminal >> encodeMouse: action button: button modifiers: modifiers pressed: pressed at: aPoint [
	"action: 0 press, 1 release, 2 motion. button: 0 none, 1 left, 2 right, 3 middle, 4 and 5 wheel."

	^ self encode: [ :bytes |
		  self library
			  mouse: handle
			  action: action
			  button: button
			  mods: modifiers
			  pressed: (pressed ifTrue: [ 1 ] ifFalse: [ 0 ])
			  x: aPoint x asFloat
			  y: aPoint y asFloat
			  into: bytes
			  size: bytes size ]
]

{ #category : 'input' }
GhosttyVTTerminal >> encodePaste: aString [

	| text |
	text := aString utf8Encoded.
	self bufferSized: text size + 32.
	^ self encode: [ :ignored | self library paste: handle text: text size: text size into: buffer size: buffer size ]
]

{ #category : 'feeding' }
GhosttyVTTerminal >> feed: aStringOrBytes [

	| bytes |
	bytes := aStringOrBytes isString ifTrue: [ aStringOrBytes utf8Encoded ] ifFalse: [ aStringOrBytes ].
	self feed: bytes size: bytes size
]

{ #category : 'feeding' }
GhosttyVTTerminal >> feed: aByteArray size: size [

	self library feed: handle bytes: aByteArray size: size
]

{ #category : 'accessing' }
GhosttyVTTerminal >> foregroundAtColumn: x row: y [

	^ grid at: y * columns + x * 4 + 2
]

{ #category : 'accessing' }
GhosttyVTTerminal >> grid [

	^ grid
]

{ #category : 'testing' }
GhosttyVTTerminal >> isAlternateScreen [

	^ (header at: 12) = 1
]

{ #category : 'testing' }
GhosttyVTTerminal >> isCursorVisible [

	^ (header at: 6) = 1
]

{ #category : 'testing' }
GhosttyVTTerminal >> isHeld [
	"True while the program asked not to show its half-drawn screen (mode 2026)."

	^ (self library isHeld: handle) = 1
]

{ #category : 'testing' }
GhosttyVTTerminal >> isMouseTracked [

	^ (header at: 13) = 1
]

{ #category : 'testing' }
GhosttyVTTerminal >> isReleased [

	^ handle isNil
]

{ #category : 'private' }
GhosttyVTTerminal >> library [

	handle ifNil: [ self error: 'This terminal was released' ].
	^ GhosttyVTLibrary uniqueInstance
]

{ #category : 'accessing' }
GhosttyVTTerminal >> lineAt: y [
	"The text of a row of the last frame, without trailing blanks."

	^ (String streamContents: [ :stream |
		   0 to: columns - 1 do: [ :x |
			   | attributes |
			   attributes := self attributesAtColumn: x row: y.
			   ((attributes bitShift: -16) bitAnd: 3) < 2 ifTrue: [ stream nextPutAll: (self textAtColumn: x row: y) ] ] ]) trimRight
]

{ #category : 'private' }
GhosttyVTTerminal >> readClusters [
	"Records: cell index, byte size, UTF-8 padded to four bytes."

	| position end |
	position := 1.
	end := header at: 11.
	[ position < end ] whileTrue: [
		| size |
		size := clusterBytes unsignedLongAt: position + 4.
		clusters
			at: (clusterBytes unsignedLongAt: position)
			put: (clusterBytes copyFrom: position + 8 to: position + 7 + size) utf8Decoded.
		position := position + 8 + (size + 3 bitClear: 3) ]
]

{ #category : 'releasing' }
GhosttyVTTerminal >> release [

	handle ifNil: [ ^ self ].
	self library free: handle.
	handle := nil
]

{ #category : 'accessing' }
GhosttyVTTerminal >> resizeColumns: newColumns rows: newRows cellWidth: width cellHeight: height [

	(self library resize: handle columns: newColumns rows: newRows cellWidth: width cellHeight: height) = 0 ifFalse: [
		self error: 'Cannot resize the terminal' ].
	columns := newColumns.
	rows := newRows.
	cellWidth := width.
	cellHeight := height.
	self resetGrid
]

{ #category : 'private' }
GhosttyVTTerminal >> resetGrid [

	grid := WordArray new: columns * rows * 4.
	dirtyRows := WordArray new: rows.
	clusters := Dictionary new
]

{ #category : 'accessing' }
GhosttyVTTerminal >> rows [

	^ rows
]

{ #category : 'accessing' }
GhosttyVTTerminal >> screenText [

	^ String cr join: ((0 to: rows - 1) collect: [ :y | self lineAt: y ])
]

{ #category : 'scrolling' }
GhosttyVTTerminal >> scrollBy: lines [
	"Negative: towards older lines."

	self library scroll: handle by: lines
]

{ #category : 'scrolling' }
GhosttyVTTerminal >> scrollOffsetFromBottom [

	^ (header at: 16) - (header at: 17) - (header at: 18)
]

{ #category : 'scrolling' }
GhosttyVTTerminal >> scrollToBottom [

	self library scrollToBottom: handle
]

{ #category : 'initialization' }
GhosttyVTTerminal >> setColumns: newColumns rows: newRows cellWidth: width cellHeight: height [

	| library |
	library := GhosttyVTLibrary uniqueInstance.
	library abiVersion = 1 ifFalse: [ self error: 'libghosttypharo.so does not match this code' ].
	handle := library newColumns: newColumns rows: newRows cellWidth: width cellHeight: height scrollback: 10000000.
	handle isNull ifTrue: [ handle := nil. self error: 'Cannot create a terminal' ].
	columns := newColumns.
	rows := newRows.
	cellWidth := width.
	cellHeight := height.
	header := WordArray new: 32.
	clusterBytes := ByteArray new: 65536.
	buffer := ByteArray new: 256.
	self resetGrid
]

{ #category : 'accessing' }
GhosttyVTTerminal >> setForeground: foreground background: background [

	self library setColors: handle foreground: foreground background: background
]

{ #category : 'accessing' }
GhosttyVTTerminal >> takeReply [
	"The bytes the terminal itself wants to send to the program, such as the answer to a cursor position query."

	| result |
	result := #[  ].
	[
		| part |
		part := self encode: [ :bytes | self library takeReply: handle into: bytes size: bytes size ].
		result := result , part.
		part isEmpty ] whileFalse.
	^ result
]

{ #category : 'accessing' }
GhosttyVTTerminal >> textAtColumn: x row: y [

	| codePoint |
	((self attributesAtColumn: x row: y) bitAnd: 16r100000) = 0 ifFalse: [
		^ clusters at: y * columns + x ifAbsent: [ ' ' ] ].
	codePoint := self codePointAtColumn: x row: y.
	^ codePoint = 0
		  ifTrue: [ ' ' ]
		  ifFalse: [ (Character codePoint: codePoint) asString ]
]

{ #category : 'accessing' }
GhosttyVTTerminal >> title [

	^ (self encode: [ :bytes | self library title: handle into: bytes size: bytes size ]) utf8Decoded
]

{ #category : 'accessing' }
GhosttyVTTerminal >> titleChanges [
	"Goes up each time the program sets the title."

	^ header at: 15
]

{ #category : 'accessing' }
GhosttyVTTerminal >> updateFrame [
	"Bring the grid up to date and answer how many rows changed."

	| count |
	count := self library
		         frame: handle
		         header: header
		         grid: grid
		         words: grid size
		         rows: dirtyRows
		         count: rows
		         clusters: clusterBytes
		         size: clusterBytes size.
	count < 0 ifTrue: [ self error: 'libghostty-vt error ' , count printString ].
	(header at: 11) > 0 ifTrue: [ self readClusters ].
	^ count
]
