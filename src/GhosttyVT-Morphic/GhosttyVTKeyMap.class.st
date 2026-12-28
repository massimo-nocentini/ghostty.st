"
From SDL scan codes (positions on the keyboard) to GhosttyKey values.
"
Class {
	#name : 'GhosttyVTKeyMap',
	#superclass : 'Object',
	#classInstVars : [
		'keys'
	],
	#category : 'GhosttyVT-Morphic',
	#package : 'GhosttyVT-Morphic'
}

{ #category : 'private' }
GhosttyVTKeyMap class >> buildKeys [

	| map |
	map := Dictionary new.
	0 to: 25 do: [ :i | map at: 4 + i put: 20 + i ]. "A to Z"
	0 to: 8 do: [ :i | map at: 30 + i put: 7 + i ]. "1 to 9"
	0 to: 11 do: [ :i | map at: 58 + i put: 121 + i ]. "F1 to F12"
	0 to: 8 do: [ :i | map at: 89 + i put: 81 + i ]. "keypad 1 to 9"
	#( 39 6 40 58 41 120 42 53 43 64 44 63 45 46 46 16 47 3 48 4 49 2 51 49 52 48 53 1 54 5 55 47 56 50 57 54
	   70 148 71 149 72 150 73 72 74 71 75 74 76 68 77 69 78 73 79 77 80 76 81 75 82 78 83 79
	   84 96 85 104 86 107 87 90 88 97 98 80 99 95 100 17 )
		pairsDo: [ :scanCode :key | map at: scanCode put: key ].
	^ map
]

{ #category : 'testing' }
GhosttyVTKeyMap class >> isFunctional: scanCode [
	"Keys that send something without producing text: Enter, Escape, Backspace, Tab, F1 to F12, the block from Insert to Up and the keypad's Enter."

	^ (scanCode between: 40 and: 43) or: [
		  (scanCode between: 58 and: 69) or: [ (scanCode between: 73 and: 82) or: [ scanCode = 88 ] ] ]
]

{ #category : 'accessing' }
GhosttyVTKeyMap class >> keyForScanCode: scanCode [
	"0: unidentified."

	^ (keys ifNil: [ keys := self buildKeys ]) at: scanCode ifAbsent: [ 0 ]
]
