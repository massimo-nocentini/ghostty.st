"
A program running on a pseudo-terminal of the GhosttyPlugin.

The plugin moves the bytes: #pumpInto: feeds the program's output to a terminal and answers at once, and `semaphore` is signalled when there is more to do, also at the end of the program. The handle goes when the program has ended and #close was sent; how it ended stays known.
"
Class {
	#name : 'GhosttyVTPty',
	#superclass : 'Object',
	#instVars : [
		'handle',
		'semaphore',
		'index',
		'isOpen',
		'pid',
		'exitStatus',
		'signal'
	],
	#category : 'GhosttyVT-Core',
	#package : 'GhosttyVT-Core'
}

{ #category : 'accessing' }
GhosttyVTPty class >> defaultEnvironment [
	"The image's environment, without what only makes sense for the VM."

	| environment |
	environment := Dictionary new.
	OSEnvironment current asDictionary keysAndValuesDo: [ :key :value | environment at: key put: value ].
	#( 'LD_LIBRARY_PATH' 'LD_PRELOAD' 'SDL_VIDEODRIVER' 'COLUMNS' 'LINES' 'TERMCAP' 'NO_COLOR' 'CI' ) do: [ :key |
		environment removeKey: key ifAbsent: [  ] ].
	environment
		at: 'TERM' put: 'xterm-256color';
		at: 'COLORTERM' put: 'truecolor';
		at: 'TERM_PROGRAM' put: 'ghostty-pharo'.
	^ environment
]

{ #category : 'instance creation' }
GhosttyVTPty class >> spawn: aCollection environment: aDictionary columns: columns rows: rows [
	"aCollection holds the absolute path of the program, then its arguments. It starts in the home directory, or in / when that cannot be opened. A program that cannot be started signals a GhosttyVTError with the reason."

	^ self new spawn: aCollection environment: aDictionary columns: columns rows: rows
]

{ #category : 'private' }
GhosttyVTPty >> checkExit [
	"Answer true when the program has ended. How it ended is nil when nobody knows."

	| current status |
	(exitStatus notNil or: [ signal notNil ]) ifTrue: [ ^ true ].
	current := handle ifNil: [ ^ true ].
	status := GhosttyVTPrimitives do: [ GhosttyVTPrimitives primPtyStatus: current ] ifStale: [ -1 ].
	status ifNil: [ ^ false ].
	(status between: 0 and: 255) ifTrue: [ exitStatus := status ].
	status > 255 ifTrue: [ signal := status - 256 ].
	^ true
]

{ #category : 'closing' }
GhosttyVTPty >> close [
	"Hang the program up, and wait for its end in the background."

	self isOpen ifFalse: [ ^ self ].
	isOpen := false.
	GhosttyVTPrimitives do: [ GhosttyVTPrimitives primPtyClose: handle ] ifStale: [  ].
	self checkExit ifTrue: [ ^ self releaseHandle ].
	"above the priority of the user interface, which may be busy"
	[ self reap ] forkAt: Processor userSchedulingPriority + 1 named: 'GhosttyVT reaper of ' , pid printString
]

{ #category : 'private' }
GhosttyVTPty >> cStrings: aCollection [
	"Each string in UTF-8, ended by a 0."

	^ ByteArray streamContents: [ :stream |
		  aCollection do: [ :each |
			  | bytes |
			  bytes := each utf8Encoded.
			  (bytes includes: 0) ifTrue: [ self error: 'NUL inside an argument' ].
			  stream
				  nextPutAll: bytes;
				  nextPut: 0 ] ]
]

{ #category : 'accessing' }
GhosttyVTPty >> exitStatus [

	^ exitStatus
]

{ #category : 'testing' }
GhosttyVTPty >> isOpen [

	^ isOpen == true
]

{ #category : 'accessing' }
GhosttyVTPty >> pid [

	^ pid
]

{ #category : 'reading' }
GhosttyVTPty >> pumpInto: aTerminal [
	"Move what waits, for 3 ms at most and one step of the terminal: input to the program, its output to aTerminal, and the terminal's replies back. Answer bytes << 2 | code: 0 the end, 1 there is more, 2 look again after 100 ms, 3 #wait."

	^ GhosttyVTPrimitives primPty: handle pumpInto: aTerminal handle budget: 3000
]

{ #category : 'closing' }
GhosttyVTPty >> reap [
	"The hangup ends most programs at once. Kill one that ignores it after 2 seconds, and give up after 4."

	| start killed |
	start := Time millisecondClockValue.
	killed := false.
	[
	[ self checkExit or: [ (Time millisecondsSince: start) > 4000 ] ] whileFalse: [
		(killed not and: [ (Time millisecondsSince: start) > 2000 ]) ifTrue: [
			killed := true.
			GhosttyVTPrimitives primPty: handle signal: 9 ].
		self waitAtMost: 100 ] ] ensure: [ self releaseHandle ] "also when this process is terminated, as SUnit does after a test"
]

{ #category : 'private' }
GhosttyVTPty >> releaseHandle [

	| old |
	old := handle.
	handle := nil.
	GhosttyVTPrimitives release: old.
	Smalltalk unregisterExternalObject: semaphore
]

{ #category : 'accessing' }
GhosttyVTPty >> resizeColumns: columns rows: rows cellWidth: width cellHeight: height [
	"The kernel sends SIGWINCH to the foreground process group. The terminal's own report of its size goes out with the next pump."

	self isOpen ifFalse: [ ^ self ].
	GhosttyVTPrimitives
		checkSystem: (GhosttyVTPrimitives primPty: handle resize: columns rows: rows width: columns * width height: rows * height)
		operation: 'primitivePtyResize'.
	semaphore signal
]

{ #category : 'accessing' }
GhosttyVTPty >> signal [
	"The signal that ended the program, or nil."

	^ signal
]

{ #category : 'instance creation' }
GhosttyVTPty >> spawn: aCollection environment: aDictionary columns: columns rows: rows [

	| result |
	GhosttyVTPrimitives ensureAvailable.
	semaphore := Semaphore new.
	index := Smalltalk registerExternalObject: semaphore.
	[
	result := self
		          start: aCollection
		          environment: aDictionary
		          directory: (aDictionary at: 'HOME' ifAbsent: [ '/' ])
		          columns: columns
		          rows: rows.
	(result < 0 and: [ (result negated bitShift: -16) = 2 "the directory" ]) ifTrue: [
		result := self start: aCollection environment: aDictionary directory: '/' columns: columns rows: rows ].
	result < 0 ifTrue: [ self startFailed: result negated program: aCollection first ].
	handle := result.
	isOpen := true.
	pid := GhosttyVTPrimitives primPtyPid: handle ] ifCurtailed: [
		handle
			ifNil: [ Smalltalk unregisterExternalObject: semaphore ]
			ifNotNil: [ self close ] ]
]

{ #category : 'private' }
GhosttyVTPty >> start: aCollection environment: aDictionary directory: aString columns: columns rows: rows [

	^ GhosttyVTPrimitives
		  primPtySpawn: aCollection first utf8Encoded
		  arguments: (self cStrings: aCollection)
		  environment: (self cStrings: (aDictionary associations collect: [ :each | each key , '=' , each value ]))
		  directory: (aString ifEmpty: [ '/' ]) utf8Encoded
		  columns: columns
		  rows: rows
		  width: 0
		  height: 0
		  semaphore: index
]

{ #category : 'private' }
GhosttyVTPty >> startFailed: anInteger program: aString [
	"anInteger is stage << 16 | errno."

	| stage reason |
	stage := #( 'a pseudo-terminal' 'its directory' 'the program' ) at: (anInteger bitShift: -16).
	reason := anInteger bitAnd: 16rFFFF.
	GhosttyVTError
		signalOperation: 'primitivePtySpawn'
		reason: reason negated
		message: 'Cannot start ' , aString , ': ' , stage , ': ' , (GhosttyVTPrimitives primErrorString: reason)
]

{ #category : 'waiting' }
GhosttyVTPty >> wait [
	"Until there is something to pump, or the program has ended. It may be nothing."

	semaphore wait
]

{ #category : 'waiting' }
GhosttyVTPty >> waitAtMost: milliseconds [

	semaphore waitTimeoutMilliseconds: milliseconds
]

{ #category : 'writing' }
GhosttyVTPty >> write: aByteArray [
	"What the program does not take now is sent later, by the pump."

	(self isOpen and: [ aByteArray isNotEmpty ]) ifFalse: [ ^ self ].
	GhosttyVTPrimitives primPty: handle write: aByteArray from: 1 count: aByteArray size
]
