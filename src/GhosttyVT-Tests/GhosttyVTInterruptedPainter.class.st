"
For tests: evaluates a block before each call of the plugin, where another process, or the user interrupt, could come in.
"
Class {
	#name : 'GhosttyVTInterruptedPainter',
	#superclass : 'GhosttyVTPainter',
	#instVars : [
		'interruption'
	],
	#category : 'GhosttyVT-Tests',
	#package : 'GhosttyVT-Tests'
}

{ #category : 'instance creation' }
GhosttyVTInterruptedPainter class >> interruption: aBlock [
	"aBlock gets the number of the call, from 1."

	| calls |
	calls := 0.
	^ (self fontName: self defaultFontName size: 14) setInterruption: [ aBlock value: (calls := calls + 1) ]
]

{ #category : 'private' }
GhosttyVTInterruptedPainter >> paintSomeRowsOf: terminal with: handle [

	interruption value.
	^ super paintSomeRowsOf: terminal with: handle
]

{ #category : 'initialization' }
GhosttyVTInterruptedPainter >> setInterruption: aBlock [

	interruption := aBlock
]
