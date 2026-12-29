"
For tests of what comes between the turns: each of my turns is one call of the plugin, whatever the speed of the machine. A fast one paints 400 x 100 cells of plain text in a single turn of the other painters.
"
Class {
	#name : 'GhosttyVTOneCallPainter',
	#superclass : 'GhosttyVTPainter',
	#category : 'GhosttyVT-Tests',
	#package : 'GhosttyVT-Tests'
}

{ #category : 'private' }
GhosttyVTOneCallPainter class >> turnMicroseconds [

	^ 0
]
