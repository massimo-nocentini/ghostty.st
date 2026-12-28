"
Paints the rows of a GhosttyVTTerminal on a Cairo surface with a monospaced font.

It calls cairo directly rather than through the Athens canvas, one text call per run of cells that look the same. The surface keeps its content, so only the rows that changed are painted again.
"
Class {
	#name : 'GhosttyVTPainter',
	#superclass : 'Object',
	#instVars : [
		'fontName',
		'fontSize',
		'surface',
		'context',
		'cellWidth',
		'cellHeight',
		'ascent',
		'faceStyle',
		'cursorBox',
		'imageSession'
	],
	#category : 'GhosttyVT-Morphic',
	#package : 'GhosttyVT-Morphic'
}

{ #category : 'accessing' }
GhosttyVTPainter class >> defaultFontName [

	^ 'DejaVu Sans Mono'
]

{ #category : 'private' }
GhosttyVTPainter class >> ensureFontConfiguration [
	"The fontconfig that comes with the VM does not know where the system keeps its configuration, and finds no font without it."

	| file |
	file := '/etc/fonts/fonts.conf'.
	((OSEnvironment current includesKey: 'FONTCONFIG_FILE') or: [ file asFileReference exists not ]) ifFalse: [
		OSEnvironment current at: 'FONTCONFIG_FILE' put: file ]
]

{ #category : 'instance creation' }
GhosttyVTPainter class >> fontName: aString size: aNumber [

	self ensureFontConfiguration.
	^ self new setFontName: aString size: aNumber
]

{ #category : 'accessing' }
GhosttyVTPainter >> cellHeight [

	^ cellHeight
]

{ #category : 'accessing' }
GhosttyVTPainter >> cellWidth [

	^ cellWidth
]

{ #category : 'cairo' }
GhosttyVTPainter >> create: aSurface [

	^ self ffiCall: #( void* cairo_create ( void* aSurface ) )
]

{ #category : 'cairo' }
GhosttyVTPainter >> destroy: cr [

	^ self ffiCall: #( void cairo_destroy ( void* cr ) )
]

{ #category : 'drawing' }
GhosttyVTPainter >> drawBackgroundOf: terminal row: y [
	"One rectangle per run of cells with the same background."

	| x columns |
	columns := terminal columns.
	x := 0.
	[ x < columns ] whileTrue: [
		| start color |
		start := x.
		color := terminal backgroundAtColumn: x row: y.
		[ (x := x + 1) < columns and: [ (terminal backgroundAtColumn: x row: y) = color ] ] whileTrue.
		self setColor: color.
		self fillX: start * cellWidth y: y * cellHeight width: x - start * cellWidth height: cellHeight ]
]

{ #category : 'drawing' }
GhosttyVTPainter >> drawCursorOf: terminal focused: focused [

	| x y style color width top |
	x := terminal cursorColumn.
	y := terminal cursorRow.
	color := terminal cursorColor.
	width := ((terminal attributesAtColumn: x row: y) bitAnd: 16r30000) = 16r10000
		         ifTrue: [ 2 * cellWidth ]
		         ifFalse: [ cellWidth ].
	top := y * cellHeight.
	style := focused ifTrue: [ terminal cursorStyle ] ifFalse: [ #hollow ].
	self setColor: color.
	style = #bar ifTrue: [ ^ self fillX: x * cellWidth y: top width: 2 height: cellHeight ].
	style = #underline ifTrue: [ ^ self fillX: x * cellWidth y: top + cellHeight - 2 width: width height: 2 ].
	style = #hollow ifTrue: [
		self setLineWidth: context to: 1.0.
		self rectangle: context x: x * cellWidth + 0.5 y: top + 0.5 width: width - 1.0 height: cellHeight - 1.0.
		^ self stroke: context ].
	self fillX: x * cellWidth y: top width: width height: cellHeight.
	self
		drawText: (terminal textAtColumn: x row: y)
		x: x
		y: y
		cells: 1
		color: (terminal backgroundAtColumn: x row: y)
		attributes: (terminal attributesAtColumn: x row: y)
]

{ #category : 'drawing' }
GhosttyVTPainter >> drawRow: y of: terminal [

	| x columns |
	self drawBackgroundOf: terminal row: y.
	columns := terminal columns.
	x := 0.
	[ x < columns ] whileTrue: [ x := self drawRunOf: terminal column: x row: y ]
]

{ #category : 'drawing' }
GhosttyVTPainter >> drawRunOf: terminal column: start row: y [
	"Draw the longest run of plain ASCII cells that look the same, or one cell of anything else, at its own place. Answer the column after it."

	| x columns attributes color codePoint run blank |
	columns := terminal columns.
	attributes := terminal attributesAtColumn: start row: y.
	color := terminal foregroundAtColumn: start row: y.
	codePoint := terminal codePointAtColumn: start row: y.
	blank := codePoint = 0 or: [ codePoint = 32 ].
	(blank and: [ (attributes bitAnd: 16r7C0) = 0 ]) ifTrue: [ ^ start + 1 ].
	(codePoint > 126 or: [ (attributes bitAnd: 16r100000) ~= 0 ]) ifTrue: [
		self drawText: (terminal textAtColumn: start row: y) x: start y: y cells: 1 color: color attributes: attributes.
		^ start + 1 ].
	run := WriteStream on: (String new: 80).
	x := start.
	[
	run nextPut: (codePoint = 0 ifTrue: [ Character space ] ifFalse: [ Character value: codePoint ]).
	x := x + 1.
	x < columns and: [
		codePoint := terminal codePointAtColumn: x row: y.
		codePoint <= 126 and: [
			(terminal attributesAtColumn: x row: y) = attributes and: [
				(terminal foregroundAtColumn: x row: y) = color ] ] ] ] whileTrue.
	self drawText: run contents x: start y: y cells: x - start color: color attributes: attributes.
	^ x
]

{ #category : 'drawing' }
GhosttyVTPainter >> drawText: aString x: x y: y cells: count color: color attributes: attributes [

	| left top width |
	left := x * cellWidth.
	top := y * cellHeight.
	self setColor: color.
	self setFace: (attributes bitAnd: 3).
	self moveTo: context x: left asFloat y: (top + ascent) asFloat.
	self showText: context string: aString utf8Encoded , #[ 0 ].
	(attributes bitAnd: 16r7C0) = 0 ifTrue: [ ^ self ].
	width := count * cellWidth.
	(attributes bitAnd: 16r700) = 0 ifFalse: [ self fillX: left y: top + ascent + 1 width: width height: 1 ].
	(attributes bitAnd: 16r40) = 0 ifFalse: [ self fillX: left y: top + (ascent * 2 // 3) width: width height: 1 ].
	(attributes bitAnd: 16r80) = 0 ifFalse: [ self fillX: left y: top width: width height: 1 ]
]

{ #category : 'accessing' }
GhosttyVTPainter >> extentFor: terminal [

	^ terminal columns * cellWidth @ (terminal rows * cellHeight)
]

{ #category : 'cairo' }
GhosttyVTPainter >> ffiLibrary [

	^ CairoLibrary uniqueInstance
]

{ #category : 'cairo' }
GhosttyVTPainter >> fill: cr [

	^ self ffiCall: #( void cairo_fill ( void* cr ) )
]

{ #category : 'drawing' }
GhosttyVTPainter >> fillX: x y: y width: width height: height [

	self rectangle: context x: x asFloat y: y asFloat width: width asFloat height: height asFloat.
	self fill: context
]

{ #category : 'cairo' }
GhosttyVTPainter >> fontExtents: cr into: aByteArray [

	^ self ffiCall: #( void cairo_font_extents ( void* cr , void* aByteArray ) )
]

{ #category : 'accessing' }
GhosttyVTPainter >> form [
	"A Form on the surface's own pixels."

	^ surface asForm
]

{ #category : 'private' }
GhosttyVTPainter >> measure [
	"cairo hints the metrics of image surfaces, so the advance is a whole number of pixels and long runs stay on the grid."

	| extents |
	extents := ByteArray new: 48.
	self setFace: 0.
	self fontExtents: context into: extents.
	ascent := (extents doubleAt: 1) ceiling.
	cellHeight := ascent + (extents doubleAt: 9) ceiling.
	self textExtents: context string: 'M' utf8Encoded , #[ 0 ] into: extents.
	cellWidth := (extents doubleAt: 33) ceiling
]

{ #category : 'cairo' }
GhosttyVTPainter >> moveTo: cr x: x y: y [

	^ self ffiCall: #( void cairo_move_to ( void* cr , double x , double y ) )
]

{ #category : 'drawing' }
GhosttyVTPainter >> paint: terminal focused: focused all: all [
	"Paint what changed in the last frame. Answer the rectangle of the surface to show again, or nil."

	| first last row |
	first := terminal rows.
	last := -1.
	row := [ :y |
	       y < terminal rows ifTrue: [
		       self drawRow: y of: terminal.
		       first := first min: y.
		       last := last max: y ] ].
	all
		ifTrue: [ 0 to: terminal rows - 1 do: row ]
		ifFalse: [
			terminal dirtyRowsDo: row.
			"the cursor was painted over a row that may not have changed"
			cursorBox = (self cursorBoxOf: terminal focused: focused) ifFalse: [
				cursorBox ifNotNil: [ row value: cursorBox second ].
				terminal isCursorVisible ifTrue: [ row value: terminal cursorRow ] ] ].
	last < 0 ifTrue: [ ^ nil ].
	cursorBox := self cursorBoxOf: terminal focused: focused.
	(cursorBox notNil and: [ cursorBox second between: first and: last ]) ifTrue: [
		self drawCursorOf: terminal focused: focused ].
	^ 0 @ (first * cellHeight) corner: terminal columns * cellWidth @ (last + 1 * cellHeight)
]

{ #category : 'private' }
GhosttyVTPainter >> cursorBoxOf: terminal focused: focused [
	"What the cursor looks like, to notice changes; nil when hidden."

	^ terminal isCursorVisible ifTrue: [
		  { terminal cursorColumn. terminal cursorRow. terminal cursorStyle. terminal cursorColor. focused } ]
]

{ #category : 'cairo' }
GhosttyVTPainter >> rectangle: cr x: x y: y width: width height: height [

	^ self ffiCall: #( void cairo_rectangle ( void* cr , double x , double y , double width , double height ) )
]

{ #category : 'releasing' }
GhosttyVTPainter >> release [
	"The surface frees itself when it is garbage collected. A context of an earlier run of the image is only a stale address."

	(context notNil and: [ imageSession == Smalltalk session ]) ifTrue: [ self destroy: context ].
	context := nil.
	surface := nil
]

{ #category : 'cairo' }
GhosttyVTPainter >> selectFace: cr family: family slant: slant weight: weight [

	^ self ffiCall: #( void cairo_select_font_face ( void* cr , void* family , int slant , int weight ) )
]

{ #category : 'drawing' }
GhosttyVTPainter >> setColor: rgb [

	self
		setSource: context
		red: ((rgb bitShift: -16) bitAnd: 255) / 255.0
		green: ((rgb bitShift: -8) bitAnd: 255) / 255.0
		blue: (rgb bitAnd: 255) / 255.0
]

{ #category : 'private' }
GhosttyVTPainter >> setFace: style [
	"Bit 0 bold, bit 1 italic, as in GhosttyStyleFlags."

	style = faceStyle ifTrue: [ ^ self ].
	faceStyle := style.
	self
		selectFace: context
		family: fontName utf8Encoded , #[ 0 ]
		slant: ((style bitAnd: 2) = 0 ifTrue: [ 0 ] ifFalse: [ 1 ])
		weight: (style bitAnd: 1)
]

{ #category : 'initialization' }
GhosttyVTPainter >> setFontName: aString size: aNumber [

	fontName := aString.
	fontSize := aNumber.
	self setSurfaceExtent: 16 @ 16.
	self measure
]

{ #category : 'cairo' }
GhosttyVTPainter >> setFontSize: cr to: size [

	^ self ffiCall: #( void cairo_set_font_size ( void* cr , double size ) )
]

{ #category : 'cairo' }
GhosttyVTPainter >> setLineWidth: cr to: width [

	^ self ffiCall: #( void cairo_set_line_width ( void* cr , double width ) )
]

{ #category : 'cairo' }
GhosttyVTPainter >> setSource: cr red: red green: green blue: blue [

	^ self ffiCall: #( void cairo_set_source_rgb ( void* cr , double red , double green , double blue ) )
]

{ #category : 'initialization' }
GhosttyVTPainter >> setSurfaceExtent: aPoint [
	"A new, empty surface: paint everything after this."

	self release.
	surface := AthensCairoSurface extent: aPoint.
	context := self create: surface getHandle.
	imageSession := Smalltalk session.
	cursorBox := nil.
	faceStyle := nil.
	self setFontSize: context to: fontSize asFloat
]

{ #category : 'cairo' }
GhosttyVTPainter >> showText: cr string: aByteArray [

	^ self ffiCall: #( void cairo_show_text ( void* cr , void* aByteArray ) )
]

{ #category : 'cairo' }
GhosttyVTPainter >> stroke: cr [

	^ self ffiCall: #( void cairo_stroke ( void* cr ) )
]

{ #category : 'cairo' }
GhosttyVTPainter >> textExtents: cr string: string into: aByteArray [

	^ self ffiCall: #( void cairo_text_extents ( void* cr , void* string , void* aByteArray ) )
]
