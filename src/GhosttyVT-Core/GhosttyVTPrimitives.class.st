"
The binding of the VM's GhosttyPlugin, on the class side only. `docs/Ghostty.md` of `massimo-nocentini/pharo-vm` is the contract.

Terminals, pseudo-terminals and painters are handles, SmallIntegers that belong to one run of the VM. A primitive that fails signals a `GhosttyVTError`; a negative answer is for the caller to judge (`check:operation:`, `checkSystem:operation:`, `checkCairo:operation:`).

`ensureAvailable` signals `GhosttyVTUnavailable` unless the VM has a plugin of my protocol. The test hook `testHook: #pluginMissing` behaves as if it had none, `testHook: nil` undoes it.
"
Class {
	#name : 'GhosttyVTPrimitives',
	#superclass : 'Object',
	#classVars : [
		'PluginInfo',
		'SessionToken',
		'TestHook'
	],
	#category : 'GhosttyVT-Core-Plugin',
	#package : 'GhosttyVT-Core',
	#tag : 'Plugin'
}

{ #category : 'checking' }
GhosttyVTPrimitives class >> check: result operation: aString [
	"result is a GhosttyResult when it is negative."

	result < 0 ifFalse: [ ^ result ].
	^ GhosttyVTError
		  signalOperation: aString
		  reason: result
		  message: aString , ': ' , (#( 'no memory' 'invalid value' 'out of space' 'no value' )
				   at: result negated
				   ifAbsent: [ 'libghostty-vt error ' , result printString ])
]

{ #category : 'checking' }
GhosttyVTPrimitives class >> checkCairo: result operation: aString [
	"result is a cairo_status_t, negated, when it is negative."

	result < 0 ifFalse: [ ^ result ].
	^ GhosttyVTError signalOperation: aString reason: result message: aString , ': error ' , result negated printString , ' of cairo'
]

{ #category : 'checking' }
GhosttyVTPrimitives class >> checkSystem: result operation: aString [
	"result is -errno when it is negative."

	result < 0 ifFalse: [ ^ result ].
	^ GhosttyVTError
		  signalOperation: aString
		  reason: result
		  message: aString , ': ' , (self primErrorString: result negated)
]

{ #category : 'handles' }
GhosttyVTPrimitives class >> do: aBlock ifStale: anotherBlock [
	"A handle is stale after its release, and when the image was started again or forked."

	^ aBlock on: GhosttyVTError do: [ :error | error isStaleHandle ifTrue: [ anotherBlock value ] ifFalse: [ error pass ] ]
]

{ #category : 'plugin' }
GhosttyVTPrimitives class >> ensureAvailable [

	| info |
	self isAvailable ifTrue: [ ^ self ].
	info := TestHook == #pluginMissing ifFalse: [ self primInfo ].
	GhosttyVTUnavailable
		signalOperation: 'primitiveInfo'
		reason: #unsupported
		message: (info
				 ifNil: [ 'This VM has no GhosttyPlugin' ]
				 ifNotNil: [ 'The GhosttyPlugin of this VM speaks protocol ' , info first printString , ', not ' , self protocolVersion printString ])
]

{ #category : 'private' }
GhosttyVTPrimitives class >> failed: aString code: code [

	self ensureAvailable.
	^ GhosttyVTError signalOperation: aString reason: code message: aString , ' failed: ' , code asString
]

{ #category : 'plugin' }
GhosttyVTPrimitives class >> isAvailable [

	^ self pluginInfo notNil
]

{ #category : 'plugin' }
GhosttyVTPrimitives class >> maximumCells [
	"How many cells a terminal can have."

	self ensureAvailable.
	^ (self pluginInfo at: 5) at: 1
]

{ #category : 'plugin' }
GhosttyVTPrimitives class >> pluginInfo [
	"What primInfo answered when first asked in this session, or nil when the plugin is missing or speaks another protocol."

	| info |
	TestHook == #pluginMissing ifTrue: [ ^ nil ].
	SessionToken == Smalltalk session ifFalse: [
		info := self primInfo.
		PluginInfo := (info notNil and: [ info first = self protocolVersion ]) ifTrue: [ info ].
		SessionToken := Smalltalk session ].
	^ PluginInfo
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primCairoBind: path [
	"path is a ByteString, of the library to paint with. Answer its version, such as 11806. Reasons: #'not found', #'unsupported operation' when it is older than 1.16"

	<primitive: 'primitiveCairoBind' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitiveCairoBind' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primErrorString: errno [
	"The system's text for errno"

	<primitive: 'primitiveErrorString' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitiveErrorString' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primInfo [
	"{ protocol. plugin version. libghostty-vt version. platform. limits { cells. pseudo-terminals. bytes of a queue. painters }. live { terminals. pseudo-terminals. painters. children not reaped. replies dropped } }, or nil without the plugin"

	<primitive: 'primitiveInfo' module: 'GhosttyPlugin' error: ec>
	^ nil
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primPainter: handle bits: bits width: width height: height grid: grid columns: columns rows: rows dirtyRows: dirtyRows count: count clusters: clusters bytes: size cursor: cursor [
	"0, or a negated cairo_status_t: then some of the rows may be painted, and the painter is of no more use"

	<primitive: 'primitivePainterPaint' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitivePainterPaint' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primPainterNew: family size: size metrics: metrics [
	"A handle, and in metrics the width, the height and the ascent of a cell; or a negated cairo_status_t. There can be 64."

	<primitive: 'primitivePainterNew' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitivePainterNew' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primPty: handle pumpInto: terminalHandle budget: microseconds [
	"Answer bytes << 2 | code: 0 the end, 1 call again, 2 call again when the semaphore is signalled or after 100 ms, 3 wait for the semaphore"

	<primitive: 'primitivePtyPump' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitivePtyPump' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primPty: handle resize: columns rows: rows width: width height: height [
	<primitive: 'primitivePtyResize' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitivePtyResize' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primPty: handle signal: number [
	<primitive: 'primitivePtySignal' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitivePtySignal' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primPty: handle write: aByteArray from: start count: count [
	"Answer how many bytes wait. The pump writes them."

	<primitive: 'primitivePtyWrite' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitivePtyWrite' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primPtyClose: handle [
	"Hangs the program up. Status, signal, pid and release still work."

	<primitive: 'primitivePtyClose' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitivePtyClose' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primPtyPid: handle [
	<primitive: 'primitivePtyPid' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitivePtyPid' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primPtySpawn: path arguments: arguments environment: environment directory: directory columns: columns rows: rows width: width height: height semaphore: index [
	"A handle, or -(stage << 16 | errno), with the stage 1 pseudo-terminal, 2 directory, 3 program. It can wait without a bound on a network file system that does not answer."

	<primitive: 'primitivePtySpawn' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitivePtySpawn' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primPtyStatus: handle [
	"nil while the program runs, 0 to 255 its exit status, 256 + the signal that ended it, -1 ended, but how is not known"

	<primitive: 'primitivePtyStatus' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitivePtyStatus' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primRelease: handle [
	<primitive: 'primitiveRelease' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitiveRelease' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primReleaseAll [
	"Answer how many there were. Every handle is stale after it."

	<primitive: 'primitiveReleaseAll' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitiveReleaseAll' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primTerminal: handle action: action key: key modifiers: modifiers consumed: consumed text: text unshifted: codePoint into: aByteArray [
	<primitive: 'primitiveTerminalKey' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitiveTerminalKey' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primTerminal: handle feed: aByteArray from: start count: count [
	"Answer how many bytes were fed: it stops after 3 ms, and may answer 0 inside a long repeat. Then call again with the rest."

	<primitive: 'primitiveTerminalFeed' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitiveTerminalFeed' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primTerminal: handle focus: aBoolean into: aByteArray [
	<primitive: 'primitiveTerminalFocus' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitiveTerminalFocus' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primTerminal: handle foreground: foreground background: background [
	<primitive: 'primitiveTerminalSetColors' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitiveTerminalSetColors' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primTerminal: handle frame: header grid: grid dirtyRows: dirtyRows clusters: clusters [
	"Copy the rows that changed and answer how many; -3 when grid or dirtyRows is too small, and then only the header is written."

	<primitive: 'primitiveTerminalFrame' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitiveTerminalFrame' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primTerminal: handle mouse: action button: button modifiers: modifiers pressed: aBoolean x: x y: y into: aByteArray [
	<primitive: 'primitiveTerminalMouse' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitiveTerminalMouse' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primTerminal: handle paste: text into: aByteArray [
	<primitive: 'primitiveTerminalPaste' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitiveTerminalPaste' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primTerminal: handle resize: columns rows: rows cellWidth: width cellHeight: height [
	<primitive: 'primitiveTerminalResize' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitiveTerminalResize' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primTerminal: handle scroll: rowsOrNil [
	"nil: to the bottom"

	<primitive: 'primitiveTerminalScroll' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitiveTerminalScroll' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primTerminal: handle takeReplyInto: aByteArray [
	"Not for a terminal that primPty:pumpInto:budget: feeds, which sends the replies itself."

	<primitive: 'primitiveTerminalTakeReply' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitiveTerminalTakeReply' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primTerminalIsHeld: handle [
	<primitive: 'primitiveTerminalIsHeld' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitiveTerminalIsHeld' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primTerminalNew: columns rows: rows cellWidth: width cellHeight: height scrollback: bytes [
	<primitive: 'primitiveTerminalNew' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitiveTerminalNew' code: ec
]

{ #category : 'primitives' }
GhosttyVTPrimitives class >> primTerminalTitle: handle [
	<primitive: 'primitiveTerminalTitle' module: 'GhosttyPlugin' error: ec>
	^ self failed: 'primitiveTerminalTitle' code: ec
]

{ #category : 'plugin' }
GhosttyVTPrimitives class >> protocolVersion [

	^ 1
]

{ #category : 'handles' }
GhosttyVTPrimitives class >> release: handle [

	self do: [ self primRelease: handle ] ifStale: [  ]
]

{ #category : 'testing' }
GhosttyVTPrimitives class >> testHook: aSymbol [
	"#pluginMissing, or nil."

	TestHook := aSymbol
]
