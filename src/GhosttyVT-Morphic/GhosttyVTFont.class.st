"
A monospaced font of cairo in one size: a painter of the GhosttyPlugin, and the size of its cells in pixels.

A family and size exists once, and all the GhosttyVTPainters that show it share it (#family:size:for:). The plugin's painter goes when the last of them sends #releaseFor:. A GhosttyVTPainter that was dropped without that no longer counts, but its font is released only when the plugin has no room for another: it has 64.

`handle` belongs to one run of the VM: in an image that was saved and started again #handle makes another.
"
Class {
	#name : 'GhosttyVTFont',
	#superclass : 'Object',
	#instVars : [
		'family',
		'size',
		'handle',
		'imageSession',
		'cellWidth',
		'cellHeight',
		'ascent',
		'users'
	],
	#classVars : [
		'Fonts'
	],
	#category : 'GhosttyVT-Morphic',
	#package : 'GhosttyVT-Morphic'
}

{ #category : 'private' }
GhosttyVTFont class >> bindCairo: path [
	"Give the plugin the cairo of the image, of which nothing else is used."

	[ GhosttyVTPrimitives primCairoBind: path utf8Encoded asString ] on: GhosttyVTError do: [ :error |
		error reason = #'not found' ifTrue: [ ^ self cairoIsMissing: path , ' is not cairo 1.16 or later, or cannot be loaded' reason: error reason ].
		error reason = #'unsupported operation' ifTrue: [ ^ self cairoIsMissing: path , ' is older' reason: error reason ].
		error pass ]
]

{ #category : 'private' }
GhosttyVTFont class >> cairoIsMissing: aString reason: anObject [

	^ GhosttyVTError
		  signalOperation: 'primitiveCairoBind'
		  reason: anObject
		  message: 'A terminal in the world needs the library cairo, 1.16 or later: ' , aString
]

{ #category : 'private' }
GhosttyVTFont class >> cairoPath [

	^ [ CairoLibrary uniqueInstance libraryName asString ]
		  on: Error
		  do: [ :error | self cairoIsMissing: error messageText asString reason: #'not found' ]
]

{ #category : 'private' }
GhosttyVTFont class >> ensureFontConfiguration [
	"The fontconfig that comes with the VM does not know where the system keeps its configuration, and finds no font without it."

	| file |
	file := '/etc/fonts/fonts.conf'.
	((OSEnvironment current includesKey: 'FONTCONFIG_FILE') or: [ file asFileReference exists not ]) ifFalse: [
		OSEnvironment current at: 'FONTCONFIG_FILE' put: file ]
]

{ #category : 'instance creation' }
GhosttyVTFont class >> family: aString size: aNumber for: aPainter [
	"The one that all share, for aPainter until it sends #releaseFor:."

	| font |
	font := GhosttyVTSession uninterrupted: [
		        (Fonts at: { aString. aNumber } ifAbsentPut: [ self new setFamily: aString size: aNumber ]) addUser: aPainter ].
	[ font handle ] ifCurtailed: [ font releaseFor: aPainter ].
	^ font
]

{ #category : 'class initialization' }
GhosttyVTFont class >> initialize [

	Fonts := Dictionary new
]

{ #category : 'private' }
GhosttyVTFont class >> releaseUnused [
	"Those of the painters that were dropped."

	Smalltalk garbageCollect.
	GhosttyVTSession uninterrupted: [ Fonts values do: [ :each | each releaseIfUnused ] ]
]

{ #category : 'private' }
GhosttyVTFont >> addUser: aPainter [

	users add: aPainter
]

{ #category : 'accessing' }
GhosttyVTFont >> cellHeight [

	^ cellHeight
]

{ #category : 'accessing' }
GhosttyVTFont >> cellWidth [

	^ cellWidth
]

{ #category : 'accessing' }
GhosttyVTFont >> handle [
	"The plugin's painter in this session."

	| new metrics |
	(handle notNil and: [ imageSession == Smalltalk session ]) ifTrue: [ ^ handle ].
	metrics := WordArray new: 3.
	new := self newHandle: metrics.
	GhosttyVTSession uninterrupted: [
		self releaseHandle. "of another process that did the same meanwhile"
		handle := new.
		imageSession := Smalltalk session.
		cellWidth := metrics at: 1.
		cellHeight := metrics at: 2.
		ascent := metrics at: 3 ].
	^ new
]

{ #category : 'private' }
GhosttyVTFont >> key [

	^ { family. size }
]

{ #category : 'private' }
GhosttyVTFont >> newHandle: metrics [

	| new |
	self class
		ensureFontConfiguration;
		bindCairo: self class cairoPath.
	new := [ self primNew: metrics ] on: GhosttyVTError do: [ :error |
		       error reason = #'resource limit exceeded' ifFalse: [ error pass ].
		       self class releaseUnused.
		       error return: (self primNew: metrics) ].
	^ GhosttyVTPrimitives checkCairo: new operation: 'primitivePainterNew'
]

{ #category : 'private' }
GhosttyVTFont >> primNew: metrics [

	^ GhosttyVTPrimitives primPainterNew: family utf8Encoded size: size asFloat metrics: metrics
]

{ #category : 'releasing' }
GhosttyVTFont >> releaseFor: aPainter [

	GhosttyVTSession uninterrupted: [
		users remove: aPainter ifAbsent: [  ].
		self releaseIfUnused ]
]

{ #category : 'private' }
GhosttyVTFont >> releaseHandle [

	(handle notNil and: [ imageSession == Smalltalk session ]) ifTrue: [ GhosttyVTPrimitives release: handle ].
	handle := nil
]

{ #category : 'private' }
GhosttyVTFont >> releaseIfUnused [
	"The set is weak: a painter that was dropped leaves it, or leaves nil."

	(users anySatisfy: [ :each | each notNil ]) ifTrue: [ ^ self ].
	self releaseHandle.
	(Fonts at: self key ifAbsent: [ nil ]) == self ifTrue: [ Fonts removeKey: self key ]
]

{ #category : 'releasing' }
GhosttyVTFont >> renew: aHandle [
	"A font that cairo has failed with stays in error. Another user may have renewed it before."

	GhosttyVTSession uninterrupted: [ handle = aHandle ifTrue: [ self releaseHandle ] ].
	^ self handle
]

{ #category : 'initialization' }
GhosttyVTFont >> setFamily: aString size: aNumber [

	family := aString.
	size := aNumber.
	users := WeakIdentitySet new
]
