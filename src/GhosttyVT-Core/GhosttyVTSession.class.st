"
A program running in a terminal: a GhosttyVTPty, a GhosttyVTTerminal and the process that has the plugin move bytes between them. It sleeps on the semaphore of the GhosttyVTPty while there is nothing to move.

That process runs above the user interface. So all sessions take turns (#turn:), and together they use at most half of the time while the image has other work, whatever their programs print.

The user interrupt (Cmd-.) and errors leave a process in a debugger, wherever it is. If it held a lock, all who want that lock would stop too, the user interface among them. So there is none: what must not be interrupted is short and runs with #uninterrupted:.
"
Class {
	#name : 'GhosttyVTSession',
	#superclass : 'Object',
	#instVars : [
		'pty',
		'terminal',
		'process',
		'imageSession',
		'bytesRead',
		'outputAction'
	],
	#classVars : [
		'IsTurnTaken',
		'Spent',
		'TurnFree'
	],
	#category : 'GhosttyVT-Core',
	#package : 'GhosttyVT-Core'
}

{ #category : 'accessing' }
GhosttyVTSession class >> defaultShell [

	^ OSEnvironment current at: 'SHELL' ifAbsent: [ '/bin/bash' ]
]

{ #category : 'private' }
GhosttyVTSession class >> freeTurn [

	IsTurnTaken := false.
	TurnFree isSignaled ifFalse: [ TurnFree signal ]
]

{ #category : 'class initialization' }
GhosttyVTSession class >> initialize [

	TurnFree := Semaphore new.
	IsTurnTaken := false.
	Spent := 0
]

{ #category : 'private' }
GhosttyVTSession class >> passTurnFrom: start [
	"To the session that waits longest: now, or after a rest."

	| rest |
	Spent := Spent + (Time microsecondClockValue - start).
	Spent > 3000 ifFalse: [ ^ self freeTurn ].
	rest := Spent // 1000 min: 100. "the clock may have been set"
	Spent := 0.
	"above the user interrupt, which never finds it"
	[ [ self restAtMost: rest ] ensure: [ self freeTurn ] ] forkAt: Processor highIOPriority named: 'GhosttyVT rest'
]

{ #category : 'private' }
GhosttyVTSession class >> restAtMost: milliseconds [
	"Until the image has nothing else to do."

	| idle probe |
	idle := Semaphore new.
	probe := [ idle signal ] forkAt: Processor userBackgroundPriority named: 'GhosttyVT idle probe'.
	(idle waitTimeoutMilliseconds: milliseconds) ifTrue: [ probe terminate ]
]

{ #category : 'instance creation' }
GhosttyVTSession class >> run: aCollection columns: columns rows: rows [

	^ self new run: aCollection environment: GhosttyVTPty defaultEnvironment columns: columns rows: rows cellWidth: 8 cellHeight: 16
]

{ #category : 'running' }
GhosttyVTSession class >> turn: aBlock [
	"All sessions pump one after the other. When they have worked for 3 ms together, others get as long. A pause of each session for itself would not do: the pumps of the others fill it. Processor yield would not either: it gives way only to the same priority.
	Nothing interrupts the process while it has the turn. An error opens its debugger after passing it on."

	^ self uninterrupted: [
		  | start answer |
		  [ IsTurnTaken ] whileTrue: [ TurnFree wait ]. "it can also return because a debugger suspended and resumed the process"
		  IsTurnTaken := true.
		  start := Time microsecondClockValue.
		  answer := [ aBlock value ] on: Error do: [ :error |
		            self passTurnFrom: start.
		            ^ error pass ].
		  self passTurnFrom: start.
		  answer ]
]

{ #category : 'private' }
GhosttyVTSession class >> uninterrupted: aBlock [
	"Above all other processes; aBlock is short and does not wait for one of them, but for its turn.
	Unlike #valueUnpreemptively, it ends with the process ready to run. There it is suspended for a moment, the user interrupt does not see it then, and takes the user interface process, which may be drawing: Pharo itself holds a lock at that time."

	| process priority |
	process := Processor activeProcess.
	priority := process priority.
	process priority: Processor highestPriority.
	^ aBlock ensure: [
		  [ process priority: priority ] forkAt: Processor highestPriority.
		  Processor yield ]
]

{ #category : 'accessing' }
GhosttyVTSession >> bytesRead [

	^ bytesRead
]

{ #category : 'closing' }
GhosttyVTSession >> close [

	| old |
	old := process.
	process := nil.
	(old notNil and: [ old ~~ Processor activeProcess ]) ifTrue: [ old terminate ].
	self ifCurrent: [
		pty close.
		terminal release ]
]

{ #category : 'private' }
GhosttyVTSession >> ifCurrent: aBlock [
	"Evaluate aBlock, which nothing interrupts, unless the session was closed: also by another process between the two questions."

	self isCurrent ifFalse: [ ^ nil ].
	^ self class uninterrupted: [ self isCurrent ifTrue: [ aBlock value ] ]
]

{ #category : 'testing' }
GhosttyVTSession >> isCurrent [
	"False in an image that was saved and started again: the process and the C memory are gone."

	^ imageSession == Smalltalk session and: [ terminal isReleased not ]
]

{ #category : 'testing' }
GhosttyVTSession >> isRunning [

	^ self isCurrent and: [ process notNil and: [ process isTerminated not ] ]
]

{ #category : 'accessing' }
GhosttyVTSession >> onOutput: aBlock [
	"aBlock is evaluated in the session's process after output came, and when the program has ended."

	outputAction := aBlock
]

{ #category : 'running' }
GhosttyVTSession >> pump [
	"Answer what GhosttyVTPty>>#pumpInto: does. 0, the end, also when the session was closed meanwhile, or the image forked."

	^ (self isCurrent and: [ pty isOpen ])
		  ifTrue: [ GhosttyVTPrimitives do: [ pty pumpInto: terminal ] ifStale: [ 0 ] ]
		  ifFalse: [ 0 ]
]

{ #category : 'accessing' }
GhosttyVTSession >> pty [

	^ pty
]

{ #category : 'accessing' }
GhosttyVTSession >> resizeColumns: columns rows: rows cellWidth: width cellHeight: height [

	self ifCurrent: [
		terminal resizeColumns: columns rows: rows cellWidth: width cellHeight: height.
		pty resizeColumns: columns rows: rows cellWidth: width cellHeight: height ]
]

{ #category : 'running' }
GhosttyVTSession >> run: aCollection environment: aDictionary columns: columns rows: rows cellWidth: width cellHeight: height [

	imageSession := Smalltalk session.
	bytesRead := 0.
	terminal := GhosttyVTTerminal columns: columns rows: rows cellWidth: width cellHeight: height.
	[ pty := GhosttyVTPty spawn: aCollection environment: aDictionary columns: columns rows: rows ] ifCurtailed: [ terminal release ].
	process := [ self runLoop ] forkAt: Processor userSchedulingPriority + 1 named: 'GhosttyVT session ' , pty pid printString
]

{ #category : 'running' }
GhosttyVTSession >> runLoop [

	[
	| answer code |
	self isCurrent ifFalse: [ ^ self ].
	answer := self class turn: [ self pump ].
	bytesRead := bytesRead + (answer bitShift: -2).
	code := answer bitAnd: 3.
	code = 0 ifTrue: [
		pty checkExit. "to have the status before anybody sees the end"
		process := nil.
		outputAction value.
		^ self ].
	"inside a long repeat the screen changes and no byte counts"
	(answer > 3 or: [ code = 1 ]) ifTrue: [ outputAction value ].
	code = 2 ifTrue: [ pty waitAtMost: 100 ].
	code = 3 ifTrue: [ pty wait ] ] repeat
]

{ #category : 'input' }
GhosttyVTSession >> send: aByteArray [
	"Send input to the program. After #close it does nothing."

	aByteArray isEmpty ifTrue: [ ^ self ].
	self ifCurrent: [
		terminal scrollToBottom.
		pty write: aByteArray ]
]

{ #category : 'accessing' }
GhosttyVTSession >> terminal [

	^ terminal
]

{ #category : 'input' }
GhosttyVTSession >> type: aString [

	self send: aString utf8Encoded
]

{ #category : 'accessing' }
GhosttyVTSession >> updateFrame [
	"As that of the terminal; after #close no row changes."

	^ (self ifCurrent: [ terminal updateFrame ]) ifNil: [ 0 ]
]
