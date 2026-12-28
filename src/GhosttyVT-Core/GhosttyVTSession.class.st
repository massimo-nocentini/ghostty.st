"
A program running in a terminal: a GhosttyVTPty, a GhosttyVTTerminal and the process that moves bytes between them.

The master side is polled (no LibUVPlugin): every 2 ms while there is output, slowing down to 20 ms when idle.
"
Class {
	#name : 'GhosttyVTSession',
	#superclass : 'Object',
	#instVars : [
		'pty',
		'terminal',
		'mutex',
		'process',
		'imageSession',
		'wakeUp',
		'bytesRead',
		'outputAction'
	],
	#category : 'GhosttyVT-Core',
	#package : 'GhosttyVT-Core'
}

{ #category : 'accessing' }
GhosttyVTSession class >> defaultShell [

	^ OSEnvironment current at: 'SHELL' ifAbsent: [ '/bin/bash' ]
]

{ #category : 'instance creation' }
GhosttyVTSession class >> run: aCollection columns: columns rows: rows [

	^ self new run: aCollection environment: GhosttyVTPty defaultEnvironment columns: columns rows: rows cellWidth: 8 cellHeight: 16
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
	self isCurrent ifFalse: [ ^ self ].
	mutex critical: [
		pty close.
		terminal release ]
]

{ #category : 'private' }
GhosttyVTSession >> drain [
	"Move the waiting output into the terminal, at most about 1 MB so that others get to run. Answer how many bytes came."

	| total size buffer |
	buffer := ByteArray new: 65536.
	total := 0.
	mutex critical: [
		[
		terminal isReleased ifTrue: [ ^ total ].
		size := pty readInto: buffer.
		size > 0 ifTrue: [
			total := total + size.
			terminal feed: buffer size: size.
			pty write: terminal takeReply ].
		size > 0 and: [ total < 1000000 ] ] whileTrue.
		pty flush ].
	bytesRead := bytesRead + total.
	^ total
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

{ #category : 'accessing' }
GhosttyVTSession >> pty [

	^ pty
]

{ #category : 'accessing' }
GhosttyVTSession >> resizeColumns: columns rows: rows cellWidth: width cellHeight: height [

	mutex critical: [
		terminal resizeColumns: columns rows: rows cellWidth: width cellHeight: height.
		pty resizeColumns: columns rows: rows cellWidth: width cellHeight: height ]
]

{ #category : 'running' }
GhosttyVTSession >> run: aCollection environment: aDictionary columns: columns rows: rows cellWidth: width cellHeight: height [

	imageSession := Smalltalk session.
	mutex := Mutex new.
	wakeUp := Semaphore new.
	bytesRead := 0.
	terminal := GhosttyVTTerminal columns: columns rows: rows cellWidth: width cellHeight: height.
	[ pty := GhosttyVTPty spawn: aCollection environment: aDictionary columns: columns rows: rows ] ifCurtailed: [ terminal release ].
	process := [ self runLoop ] forkAt: Processor userSchedulingPriority + 1 named: 'GhosttyVT session ' , pty pid printString
]

{ #category : 'running' }
GhosttyVTSession >> runLoop [

	| pause |
	pause := 2.
	[
	self isCurrent ifFalse: [ ^ self ].
	pause := self drain > 0
		         ifTrue: [
			         outputAction value.
			         2 ]
		         ifFalse: [ pause + 2 min: 20 ].
	(pause = 20 and: [ pty checkExit ]) ifTrue: [
		self drain. "what came before the end"
		process := nil.
		outputAction value.
		^ self ].
	(wakeUp waitTimeoutMilliseconds: pause) ifFalse: [ pause := 2 ] ] repeat
]

{ #category : 'input' }
GhosttyVTSession >> send: aByteArray [
	"Send input to the program."

	aByteArray isEmpty ifTrue: [ ^ self ].
	self isCurrent ifFalse: [ ^ self ].
	mutex critical: [
		terminal scrollToBottom.
		pty write: aByteArray ].
	wakeUp signal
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

	^ mutex critical: [ terminal updateFrame ]
]
