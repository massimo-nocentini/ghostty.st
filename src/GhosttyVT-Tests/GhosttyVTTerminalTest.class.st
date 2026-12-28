Class {
	#name : 'GhosttyVTTerminalTest',
	#superclass : 'TestCase',
	#instVars : [
		'terminal'
	],
	#category : 'GhosttyVT-Tests',
	#package : 'GhosttyVT-Tests'
}

{ #category : 'running' }
GhosttyVTTerminalTest >> setUp [

	super setUp.
	terminal := GhosttyVTTerminal columns: 20 rows: 5
]

{ #category : 'running' }
GhosttyVTTerminalTest >> tearDown [

	terminal release.
	super tearDown
]

{ #category : 'private' }
GhosttyVTTerminalTest >> show: aString [
	"\e stands for escape."

	terminal feed: (aString copyReplaceAll: '\e' with: Character escape asString).
	^ terminal updateFrame
]

{ #category : 'tests' }
GhosttyVTTerminalTest >> testAlternateScreen [

	self show: 'before'.
	self show: '\e[?1049h\e[Hinside'.
	self assert: terminal isAlternateScreen.
	self assert: (terminal lineAt: 0) equals: 'inside'.
	self show: '\e[?1049l'.
	self deny: terminal isAlternateScreen.
	self assert: (terminal lineAt: 0) equals: 'before'
]

{ #category : 'tests' }
GhosttyVTTerminalTest >> testClusterAndWideCharacters [

	self show: 'e' , (Character codePoint: 16r301) asString , (Character codePoint: 16r4E2D) asString , '.'.
	self assert: (terminal textAtColumn: 0 row: 0) size equals: 2.
	self assert: (terminal codePointAtColumn: 1 row: 0) equals: 16r4E2D.
	self assert: ((terminal attributesAtColumn: 1 row: 0) bitAnd: 16r30000) equals: 16r10000.
	self assert: (terminal textAtColumn: 3 row: 0) equals: '.'.
	self assert: (terminal lineAt: 0) size equals: 4
]

{ #category : 'tests' }
GhosttyVTTerminalTest >> testClustersFollowTheirRows [

	| accented |
	accented := 'e' , (Character codePoint: 16r301) asString.
	self show: accented , 'x' , accented , String crlf , 'y' , accented.
	self assert: (terminal textAtColumn: 2 row: 0) equals: accented.
	self assert: (terminal textAtColumn: 1 row: 1) equals: accented.
	self show: '\e[2;1Hplain'.
	self assert: (terminal lineAt: 0) equals: accented , 'x' , accented.
	self assert: (terminal lineAt: 1) equals: 'plain'.
	self show: '\e[1;1Hz'.
	self assert: (terminal lineAt: 0) equals: 'zx' , accented
]

{ #category : 'tests' }
GhosttyVTTerminalTest >> testColors [

	self show: '\e[31mr\e[38;5;46mp\e[38;2;1;2;3mt\e[0m\e[48;2;4;5;6mb\e[0;7mi\e[0;1;4mu'.
	self deny: (terminal foregroundAtColumn: 0 row: 0) equals: terminal defaultForeground.
	self assert: (terminal foregroundAtColumn: 1 row: 0) equals: 16r00FF00.
	self assert: (terminal foregroundAtColumn: 2 row: 0) equals: 16r010203.
	self assert: (terminal backgroundAtColumn: 3 row: 0) equals: 16r040506.
	self assert: (terminal foregroundAtColumn: 4 row: 0) equals: terminal defaultBackground.
	self assert: (terminal backgroundAtColumn: 4 row: 0) equals: terminal defaultForeground.
	self assert: ((terminal attributesAtColumn: 5 row: 0) bitAnd: 16r701) equals: 16r101
]

{ #category : 'tests' }
GhosttyVTTerminalTest >> testGridGrowsWithTheTerminal [
	"When the plugin says that the grid is too small, nothing is lost."

	terminal feed: 'kept'.
	terminal instVarNamed: #grid put: (WordArray new: 4).
	self assert: terminal updateFrame equals: 5.
	self assert: (terminal lineAt: 0) equals: 'kept'.
	self assert: terminal grid size equals: 20 * 5 * 4
]

{ #category : 'tests' }
GhosttyVTTerminalTest >> testKeysFollowTheModes [

	self assert: (terminal encodeKey: 22 modifiers: 2 text: 'c' unshifted: 99) equals: #[ 3 ].
	self assert: (terminal encodeKey: 78 modifiers: 0 text: '' unshifted: 0) equals: #[ 27 91 65 ].
	self show: '\e[?1h'.
	self assert: (terminal encodeKey: 78 modifiers: 0 text: '' unshifted: 0) equals: #[ 27 79 65 ].
	self assert: (terminal encodeKey: 58 modifiers: 0 text: '' unshifted: 0) equals: #[ 13 ].
	self assert: (terminal encodeKey: 21 modifiers: 4 text: 'b' unshifted: 98) equals: #[ 27 98 ]
]

{ #category : 'tests' }
GhosttyVTTerminalTest >> testLargestSize [

	| limit |
	limit := GhosttyVTPrimitives maximumCells.
	self assert: (GhosttyVTTerminal largestSizeWithin: 80 @ 24) equals: 80 @ 24.
	self assert: (GhosttyVTTerminal largestSizeWithin: 1000 @ 1000) equals: 1000 @ (limit // 1000).
	self assert: (GhosttyVTTerminal largestSizeWithin: 100000 @ 100000) equals: 65535 @ (limit // 65535).
	self should: [ terminal resizeColumns: 1000 rows: 1000 cellWidth: 8 cellHeight: 16 ] raise: GhosttyVTError.
	self assert: terminal columns equals: 20
]

{ #category : 'tests' }
GhosttyVTTerminalTest >> testLongRepeatIsFedWhole [
	"In many calls of the plugin, some of which feed no byte."

	self show: '\e[?69h\e[1;20sa\e[65535b\e[2;1Hend'.
	self assert: (terminal lineAt: 1) equals: 'end' , (String new: 17 withAll: $a)
]

{ #category : 'tests' }
GhosttyVTTerminalTest >> testMouseIsReportedWhenAsked [

	self assert: (terminal encodeMouse: 0 button: 1 modifiers: 0 pressed: true at: 20 @ 40) isEmpty.
	self show: '\e[?1000h\e[?1006h'.
	self assert: terminal isMouseTracked.
	self assert: (terminal encodeMouse: 0 button: 1 modifiers: 0 pressed: true at: 20 @ 40) utf8Decoded equals: Character escape asString , '[<0;3;3M'
]

{ #category : 'tests' }
GhosttyVTTerminalTest >> testOnlyChangedRowsAreDirty [

	| rows |
	self assert: (self show: 'one') equals: 5.
	self assert: terminal updateFrame equals: 0.
	self assert: (self show: '\e[4;1Hfour') > 0.
	rows := OrderedCollection new.
	terminal dirtyRowsDo: [ :y | rows add: y ].
	self assert: (rows includes: 3).
	self deny: (rows includes: 2)
]

{ #category : 'tests' }
GhosttyVTTerminalTest >> testPasteIsBracketedWhenAsked [

	self assert: (terminal encodePaste: 'ab') utf8Decoded equals: 'ab'.
	self show: '\e[?2004h'.
	self assert: (terminal encodePaste: 'ab') utf8Decoded equals: Character escape asString , '[200~ab' , Character escape asString , '[201~'.
	self assert: (terminal encodePaste: (String new: 5000 withAll: $x)) size equals: 5012
]

{ #category : 'tests' }
GhosttyVTTerminalTest >> testQueriesAreAnswered [

	self show: 'abc\e[6n'.
	self assert: terminal takeReply utf8Decoded equals: Character escape asString , '[1;4R'.
	self assert: terminal takeReply isEmpty
]

{ #category : 'tests' }
GhosttyVTTerminalTest >> testReleaseTwice [

	terminal release.
	terminal release.
	self assert: terminal isReleased.
	self should: [ terminal feed: 'x' ] raise: Error
]

{ #category : 'tests' }
GhosttyVTTerminalTest >> testResizeReflows [

	self show: 'abcdefghijklmnop'.
	terminal resizeColumns: 10 rows: 4 cellWidth: 8 cellHeight: 16.
	terminal updateFrame.
	self assert: (terminal lineAt: 0) equals: 'abcdefghij'.
	self assert: (terminal lineAt: 1) equals: 'klmnop'
]

{ #category : 'tests' }
GhosttyVTTerminalTest >> testScrollback [

	1 to: 50 do: [ :i | self show: i printString , String crlf ].
	self assert: (terminal lineAt: 0) equals: '47'.
	terminal scrollBy: -10.
	terminal updateFrame.
	self assert: (terminal lineAt: 0) equals: '37'.
	self assert: terminal scrollOffsetFromBottom equals: 10.
	terminal scrollToBottom.
	terminal updateFrame.
	self assert: (terminal lineAt: 0) equals: '47'
]

{ #category : 'tests' }
GhosttyVTTerminalTest >> testTitleBellAndHold [

	self show: '\e]2;Hello' , (Character value: 7) asString.
	self assert: terminal title equals: 'Hello'.
	self assert: terminal titleChanges equals: 1.
	self assert: terminal bells equals: 0.
	self show: (Character value: 7) asString.
	self assert: terminal bells equals: 1.
	self show: '\e[?2026h'.
	self assert: terminal isHeld.
	self show: '\e[?2026l'.
	self deny: terminal isHeld
]

{ #category : 'tests' }
GhosttyVTTerminalTest >> testTitleThatIsNotUTF8 [
	"The library ignores it."

	terminal feed: #[ 27 93 50 59 97 255 98 7 ].
	terminal updateFrame.
	self assert: terminal title isEmpty
]
