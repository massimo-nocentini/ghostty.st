"
A process running on a pseudo-terminal, started through the VM's libtty. The master side is non-blocking: #readInto: answers at once.
"
Class {
	#name : 'GhosttyVTPty',
	#superclass : 'Object',
	#instVars : [
		'fd',
		'pid',
		'exitStatus',
		'signal',
		'pending'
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

{ #category : 'accessing' }
GhosttyVTPty class >> launcher [
	"The program that gives the child default signals and no descriptors of the VM (helper/pgt-launch.c)."

	^ (GhosttyVTLibrary uniqueInstance unix64LibraryName asFileReference parent / 'pgt-launch') fullName
]

{ #category : 'instance creation' }
GhosttyVTPty class >> spawn: aCollection environment: aDictionary columns: columns rows: rows [
	"aCollection holds the absolute path of the program, then its arguments. It starts in the home directory."

	^ self new spawn: aCollection environment: aDictionary columns: columns rows: rows
]

{ #category : 'private' }
GhosttyVTPty >> checkExit [
	"Answer true when the child has ended, reaping it."

	| status |
	(exitStatus notNil or: [ signal notNil ]) ifTrue: [ ^ true ].
	pid ifNil: [ ^ true ].
	status := ByteArray new: 4.
	(self posix waitpid: pid status: status options: 1 "WNOHANG") = pid ifFalse: [ ^ false ].
	(status at: 1) = 16r7F ifTrue: [ ^ false ]. "stopped, not ended"
	((status at: 1) bitAnd: 16r7F) = 0
		ifTrue: [ exitStatus := status at: 2 ]
		ifFalse: [ signal := (status at: 1) bitAnd: 16r7F ].
	^ true
]

{ #category : 'closing' }
GhosttyVTPty >> close [
	"Close the master side, which hangs up the child, and reap it in the background."

	fd ifNil: [ ^ self ].
	self posix close: fd.
	fd := nil.
	pending := nil.
	self checkExit ifTrue: [ ^ self ].
	[
		| tries |
		tries := 0.
		[ self checkExit ] whileFalse: [
			(tries := tries + 1) = 40 ifTrue: [ self posix kill: pid signal: 9 ].
			tries > 80 ifTrue: [ ^ self ].
			(Delay forMilliseconds: 50) wait ] ]
		forkAt: Processor userBackgroundPriority
		named: 'GhosttyVT reaper of ' , pid printString
]

{ #category : 'private' }
GhosttyVTPty >> cStrings: aCollection during: aBlock [
	"Evaluate aBlock with a NULL-terminated char*[] in C memory."

	| table strings |
	strings := aCollection collect: [ :each |
		           | bytes |
		           bytes := each utf8Encoded.
		           (bytes includes: 0) ifTrue: [ self error: 'NUL inside an argument' ].
		           (ExternalAddress gcallocate: bytes size + 1)
			           replaceFrom: 1 to: bytes size with: bytes startingAt: 1;
			           byteAt: bytes size + 1 put: 0;
			           yourself ].
	table := ByteArray new: strings size + 1 * 8.
	strings withIndexDo: [ :each :index | table pointerAt: index - 1 * 8 + 1 put: each ].
	^ [ aBlock value: table ] ensure: [ strings size "keeps the strings alive" ]
]

{ #category : 'accessing' }
GhosttyVTPty >> exitStatus [

	^ exitStatus
]

{ #category : 'accessing' }
GhosttyVTPty >> fd [

	^ fd
]

{ #category : 'writing' }
GhosttyVTPty >> flush [
	"Write what the kernel accepts now; the rest stays pending. The kernel's input queue of a terminal is about 4 KB, so long pastes take several rounds."

	| written |
	[ fd notNil and: [ pending isNotEmpty ] ] whileTrue: [
		written := self posix write: fd from: pending size: pending size.
		written <= 0 ifTrue: [ ^ self ].
		pending := pending copyFrom: written + 1 to: pending size ]
]

{ #category : 'testing' }
GhosttyVTPty >> isOpen [

	^ fd notNil
]

{ #category : 'accessing' }
GhosttyVTPty >> pid [

	^ pid
]

{ #category : 'private' }
GhosttyVTPty >> posix [

	^ GhosttyVTPosix uniqueInstance
]

{ #category : 'reading' }
GhosttyVTPty >> readInto: aByteArray [
	"Answer how many bytes were read: 0 when there are none now."

	fd ifNil: [ ^ 0 ].
	^ (self posix read: fd into: aByteArray size: aByteArray size) max: 0
]

{ #category : 'accessing' }
GhosttyVTPty >> resizeColumns: columns rows: rows cellWidth: width cellHeight: height [
	"The kernel sends SIGWINCH to the foreground process group."

	| size |
	fd ifNil: [ ^ self ].
	size := ByteArray new: 8.
	{ rows. columns. columns * width. rows * height } withIndexDo: [ :each :index |
		size unsignedShortAt: index - 1 * 2 + 1 put: (each min: 65535) ].
	(self posix ioctl: fd request: 16r5414 "TIOCSWINSZ" argument: size) = 0 ifFalse: [
		self error: 'TIOCSWINSZ failed' ]
]

{ #category : 'accessing' }
GhosttyVTPty >> signal [
	"The signal that ended the child, or nil."

	^ signal
]

{ #category : 'instance creation' }
GhosttyVTPty >> spawn: aCollection environment: aDictionary columns: columns rows: rows [

	| flags launcher home |
	pending := ByteArray new.
	aCollection first asFileReference exists ifFalse: [ self error: 'No program ' , aCollection first ].
	launcher := self class launcher.
	launcher asFileReference exists ifFalse: [ self error: 'No ' , launcher ].
	home := aDictionary at: 'HOME' ifAbsent: [ '/' ].
	flags := 8r2 "O_RDWR" bitOr: (8r400 "O_NOCTTY" bitOr: 8r2000000 "O_CLOEXEC").
	fd := self posix openpt: flags.
	fd < 0 ifTrue: [ fd := nil. self error: 'posix_openpt failed' ].
	[
		(self posix grantpt: fd) = 0 ifFalse: [ self error: 'grantpt failed' ].
		(self posix unlockpt: fd) = 0 ifFalse: [ self error: 'unlockpt failed' ].
		self resizeColumns: columns rows: rows cellWidth: 0 cellHeight: 0.
		(self posix fcntl: fd command: 4 "F_SETFL" argument: 8r4002 "O_RDWR | O_NONBLOCK") = 0 ifFalse: [
			self error: 'O_NONBLOCK failed' ].
		self
			cStrings: { launcher. home } , aCollection
			during: [ :argv |
				self
					cStrings: (aDictionary associations collect: [ :each | each key , '=' , each value ])
					during: [ :envp |
						pid := GhosttyVTLibTTY uniqueInstance
							       spawn: fd
							       path: launcher utf8Encoded , #[ 0 ]
							       arguments: argv
							       environment: envp ] ].
		pid > 0 ifFalse: [ pid := nil. self error: 'tty_spawn failed' ] ]
		ifCurtailed: [ self close ]
]

{ #category : 'writing' }
GhosttyVTPty >> write: aByteArray [

	fd ifNil: [ ^ self ].
	pending := pending , aByteArray.
	self flush
]
