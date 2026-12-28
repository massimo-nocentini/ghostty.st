"
A libghostty-vt terminal and the image's copy of its screen.

#feed:size: gives it the output of a program and #updateFrame copies the rows that changed into `grid`, four words per cell: codepoint, foreground (0xRRGGBB), background and attributes (see docs/Ghostty.md of the VM). `clusters` holds, for each row, the text of its cells of several code points, as the plugin wrote it, or nil. Rows and columns count from 0, as in terminals.

The terminal itself is in the GhosttyPlugin, until #release.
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
		'buffer',
		'frameNumber'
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
GhosttyVTTerminal class >> largestSizeWithin: aPoint [
	"aPoint, columns @ rows, with fewer rows when the plugin has no terminal of so many cells."

	| columns |
	columns := aPoint x min: 65535.
	^ columns @ (aPoint y min: (GhosttyVTPrimitives maximumCells // columns min: 65535))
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

{ #category : 'private' }
GhosttyVTTerminal >> clusterAt: cell row: y [
	"The text of a cell of several code points, or nil. Records: cell index, byte size, UTF-8 padded to four bytes."

	| records position size |
	records := (clusters at: y + 1) ifNil: [ ^ nil ].
	position := 1.
	[ position < records size ] whileTrue: [
		size := records unsignedLongAt: position + 4.
		(records unsignedLongAt: position) = cell ifTrue: [
			^ (records copyFrom: position + 8 to: position + 7 + size) utf8Decoded ].
		position := position + 8 + (size + 3 bitClear: 3) ].
	^ nil
]

{ #category : 'accessing' }
GhosttyVTTerminal >> clustersOfRows: aWordArray count: count [
	"The records of these rows, which ascend, as the plugin's painter wants them."

	| parts size result position |
	parts := OrderedCollection new.
	size := 0.
	1 to: count do: [ :i |
		(clusters at: (aWordArray at: i) + 1 ifAbsent: [ nil ]) ifNotNil: [ :records |
			parts add: records.
			size := size + records size ] ].
	result := ByteArray new: size.
	position := 1.
	parts do: [ :records |
		result replaceFrom: position to: position + records size - 1 with: records startingAt: 1.
		position := position + records size ].
	^ result
]

{ #category : 'accessing' }
GhosttyVTTerminal >> codePointAtColumn: x row: y [

	^ grid at: y * columns + x * 4 + 1
]

{ #category : 'accessing' }
GhosttyVTTerminal >> columns [

	^ columns
]

{ #category : 'private' }
GhosttyVTTerminal >> copyFrame [

	^ self primitives primTerminal: handle frame: header grid: grid dirtyRows: dirtyRows clusters: clusterBytes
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

	| changed |
	changed := dirtyRows. "another process may give the terminal another size"
	1 to: ((header at: 1) min: changed size) do: [ :index | aBlock value: (changed at: index) ]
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

	^ self encode: [ :bytes | self primitives primTerminal: handle focus: gained into: bytes ]
]

{ #category : 'input' }
GhosttyVTTerminal >> encodeKey: key modifiers: modifiers text: aString unshifted: codePoint [
	"key is a GhosttyKey. Answer the bytes the program expects for it in the terminal's present modes."

	^ self encode: [ :bytes |
		  self primitives
			  primTerminal: handle
			  action: 1
			  key: key
			  modifiers: modifiers
			  consumed: 0
			  text: aString utf8Encoded
			  unshifted: codePoint
			  into: bytes ]
]

{ #category : 'input' }
GhosttyVTTerminal >> encodeMouse: action button: button modifiers: modifiers pressed: pressed at: aPoint [
	"action: 0 press, 1 release, 2 motion. button: 0 none, 1 left, 2 right, 3 middle, 4 and 5 wheel."

	^ self encode: [ :bytes |
		  self primitives
			  primTerminal: handle
			  mouse: action
			  button: button
			  modifiers: modifiers
			  pressed: pressed
			  x: aPoint x asFloat
			  y: aPoint y asFloat
			  into: bytes ]
]

{ #category : 'input' }
GhosttyVTTerminal >> encodePaste: aString [

	| text |
	text := aString utf8Encoded.
	self bufferSized: text size + 12. "the brackets"
	^ self encode: [ :bytes | self primitives primTerminal: handle paste: text into: bytes ]
]

{ #category : 'feeding' }
GhosttyVTTerminal >> feed: aStringOrBytes [

	| bytes |
	bytes := aStringOrBytes isString ifTrue: [ aStringOrBytes utf8Encoded ] ifFalse: [ aStringOrBytes ].
	self feed: bytes size: bytes size
]

{ #category : 'feeding' }
GhosttyVTTerminal >> feed: aByteArray size: size [
	"The plugin stops after 3 ms, so that other processes get to run between the calls."

	| done |
	done := 0.
	[ done < size ] whileTrue: [
		done := done + (self primitives primTerminal: handle feed: aByteArray from: done + 1 count: size - done) ]
]

{ #category : 'accessing' }
GhosttyVTTerminal >> foregroundAtColumn: x row: y [

	^ grid at: y * columns + x * 4 + 2
]

{ #category : 'accessing' }
GhosttyVTTerminal >> frameNumber [
	"How often #updateFrame was sent. Who keeps a picture of the rows sees by it that another one has taken a frame, with its #dirtyRowsDo:."

	^ frameNumber
]

{ #category : 'accessing' }
GhosttyVTTerminal >> grid [

	^ grid
]

{ #category : 'accessing' }
GhosttyVTTerminal >> handle [
	"The plugin's, or nil after #release."

	^ handle
]

{ #category : 'testing' }
GhosttyVTTerminal >> isAlternateScreen [

	^ (header at: 12) = 1
]

{ #category : 'testing' }
GhosttyVTTerminal >> isCursorVisible [
	"Not outside the grid, where it can be when the program has switched to 132 columns: the grid keeps those of the window."

	^ (header at: 6) = 1 and: [ self cursorColumn < columns and: [ self cursorRow < rows ] ]
]

{ #category : 'testing' }
GhosttyVTTerminal >> isHeld [
	"True while the program asked not to show its half-drawn screen (mode 2026)."

	^ self primitives primTerminalIsHeld: handle
]

{ #category : 'testing' }
GhosttyVTTerminal >> isMouseTracked [

	^ (header at: 13) = 1
]

{ #category : 'testing' }
GhosttyVTTerminal >> isReleased [

	^ handle isNil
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
GhosttyVTTerminal >> primitives [

	handle ifNil: [ self error: 'This terminal was released' ].
	^ GhosttyVTPrimitives
]

{ #category : 'releasing' }
GhosttyVTTerminal >> release [

	handle ifNil: [ ^ self ].
	GhosttyVTPrimitives release: handle.
	handle := nil
]

{ #category : 'accessing' }
GhosttyVTTerminal >> resizeColumns: newColumns rows: newRows cellWidth: width cellHeight: height [

	GhosttyVTPrimitives
		check: (self primitives primTerminal: handle resize: newColumns rows: newRows cellWidth: width cellHeight: height)
		operation: 'primitiveTerminalResize'.
	cellWidth := width.
	cellHeight := height.
	self setGridColumns: newColumns rows: newRows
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

	GhosttyVTPrimitives check: (self primitives primTerminal: handle scroll: lines) operation: 'primitiveTerminalScroll'
]

{ #category : 'scrolling' }
GhosttyVTTerminal >> scrollOffsetFromBottom [

	^ (header at: 16) - (header at: 17) - (header at: 18)
]

{ #category : 'scrolling' }
GhosttyVTTerminal >> scrollToBottom [

	GhosttyVTPrimitives check: (self primitives primTerminal: handle scroll: nil) operation: 'primitiveTerminalScroll'
]

{ #category : 'initialization' }
GhosttyVTTerminal >> setColumns: newColumns rows: newRows cellWidth: width cellHeight: height [

	GhosttyVTPrimitives ensureAvailable.
	handle := GhosttyVTPrimitives
		          check: (GhosttyVTPrimitives
				           primTerminalNew: newColumns
				           rows: newRows
				           cellWidth: width
				           cellHeight: height
				           scrollback: 10000000)
		          operation: 'primitiveTerminalNew'.
	cellWidth := width.
	cellHeight := height.
	header := WordArray new: 32.
	buffer := ByteArray new: 256.
	frameNumber := 0.
	self setGridColumns: newColumns rows: newRows
]

{ #category : 'private' }
GhosttyVTTerminal >> setGridColumns: newColumns rows: newRows [
	"The next frame fills it: a changed size changes every row."

	columns := newColumns.
	rows := newRows.
	grid := WordArray new: columns * rows * 4.
	dirtyRows := WordArray new: rows.
	clusters := Array new: rows.
	"a letter and its accent in every cell take 12 bytes a cell; what finds no room loses its accents"
	clusterBytes := ByteArray new: (columns * rows * 16 max: 65536)
]

{ #category : 'accessing' }
GhosttyVTTerminal >> setForeground: foreground background: background [

	GhosttyVTPrimitives
		check: (self primitives primTerminal: handle foreground: foreground background: background)
		operation: 'primitiveTerminalSetColors'
]

{ #category : 'private' }
GhosttyVTTerminal >> splitClusters [
	"Give each row that changed its own records, so that the others keep theirs."

	| position end |
	self dirtyRowsDo: [ :y | clusters at: y + 1 put: nil ].
	position := 1.
	end := header at: 11.
	[ position < end ] whileTrue: [
		| start y |
		start := position.
		y := (clusterBytes unsignedLongAt: start) // columns.
		[
		position := position + 8 + ((clusterBytes unsignedLongAt: position + 4) + 3 bitClear: 3).
		position < end and: [ (clusterBytes unsignedLongAt: position) // columns = y ] ] whileTrue.
		clusters at: y + 1 put: (clusterBytes copyFrom: start to: position - 1) ]
]

{ #category : 'accessing' }
GhosttyVTTerminal >> takeReply [
	"The bytes the terminal itself wants to send to the program, such as the answer to a cursor position query. The pump of a GhosttyVTPty sends them itself."

	| result |
	result := #[  ].
	[
		| part |
		part := self encode: [ :bytes | self primitives primTerminal: handle takeReplyInto: bytes ].
		result := result , part.
		part isEmpty ] whileFalse.
	^ result
]

{ #category : 'accessing' }
GhosttyVTTerminal >> textAtColumn: x row: y [

	| codePoint |
	((self attributesAtColumn: x row: y) bitAnd: 16r100000) = 0 ifFalse: [
		^ (self clusterAt: y * columns + x row: y) ifNil: [ ' ' ] ].
	codePoint := self codePointAtColumn: x row: y.
	^ codePoint = 0
		  ifTrue: [ ' ' ]
		  ifFalse: [ (Character codePoint: codePoint) asString ]
]

{ #category : 'accessing' }
GhosttyVTTerminal >> title [

	^ (self primitives primTerminalTitle: handle) utf8Decoded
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
	count := self copyFrame.
	count = -3 ifTrue: [ "the grid is too small: the header says how large it must be"
		self setGridColumns: (header at: 2) rows: (header at: 3).
		count := self copyFrame ].
	GhosttyVTPrimitives check: count operation: 'primitiveTerminalFrame'.
	self splitClusters.
	frameNumber := frameNumber + 1.
	^ count
]
