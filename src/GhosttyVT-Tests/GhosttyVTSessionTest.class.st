"
Real programs on a real pseudo-terminal.
"
Class {
	#name : 'GhosttyVTSessionTest',
	#superclass : 'TestCase',
	#instVars : [
		'session'
	],
	#category : 'GhosttyVT-Tests',
	#package : 'GhosttyVT-Tests'
}

{ #category : 'private' }
GhosttyVTSessionTest >> screen [

	session updateFrame.
	^ session terminal screenText
]

{ #category : 'private' }
GhosttyVTSessionTest >> shell [
	"A bash with a known prompt."

	self start: #( '/bin/bash' '--norc' '--noprofile' '-i' ).
	session type: 'PS1="READY> "; clear' , String cr.
	self waitFor: [ (self screen beginsWith: 'READY>') ]
]

{ #category : 'private' }
GhosttyVTSessionTest >> start: aCollection [

	session := GhosttyVTSession run: aCollection columns: 80 rows: 24
]

{ #category : 'running' }
GhosttyVTSessionTest >> tearDown [

	session ifNotNil: [ session close ].
	super tearDown
]

{ #category : 'private' }
GhosttyVTSessionTest >> type: aString [

	session type: aString , String cr
]

{ #category : 'private' }
GhosttyVTSessionTest >> waitFor: aBlock [

	| start |
	start := Time millisecondClockValue.
	[ aBlock value ] whileFalse: [
		(Time millisecondsSince: start) > 8000 ifTrue: [ ^ self fail: 'Timeout. Screen: ' , self screen trimRight ].
		(Delay forMilliseconds: 20) wait ]
]

{ #category : 'private' }
GhosttyVTSessionTest >> waitForText: aString [

	self waitFor: [ self screen includesSubstring: aString ]
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testAnsiColors [

	| y |
	self shell.
	self type: 'printf "\033[31mRED\033[0m \033[48;5;21mBLUE\033[0m \033[38;2;255;128;0mTRUE\033[0m\n"'.
	self waitFor: [ self screen lines anySatisfy: [ :line | line = 'RED BLUE TRUE' ] ].
	y := (self screen lines indexOf: 'RED BLUE TRUE') - 1.
	self assert: (session terminal foregroundAtColumn: 0 row: y) equals: 16rCC6666. "Ghostty's red"
	self assert: (session terminal backgroundAtColumn: 4 row: y) equals: 16r0000FF.
	self assert: (session terminal foregroundAtColumn: 9 row: y) equals: 16rFF8000
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testCloseHangsUpAndReaps [

	| pid |
	self start: #( '/bin/sleep' '100' ).
	pid := session pty pid.
	"closing before the child has opened its terminal ends it with status 127"
	self waitFor: [ ('/proc/' , pid printString , '/cmdline') asFileReference contents beginsWith: '/bin/sleep' ].
	session close.
	self waitFor: [ session pty checkExit ].
	self assert: session pty signal equals: 1.
	self deny: ('/proc' asFileReference / pid printString) exists.
	session := nil
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testControlCInterrupts [

	self shell.
	self type: 'sleep 100; echo status=$?'.
	self waitForText: 'sleep 100'.
	(Delay forMilliseconds: 200) wait.
	session send: (session terminal encodeKey: 22 modifiers: 2 text: 'c' unshifted: 99).
	"bash gives up the whole list on an interrupt, so ask afterwards"
	self waitForText: '^C'.
	self type: 'echo status=$?'.
	self waitForText: 'status=130'
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testControlZAndJobs [

	self shell.
	self type: 'sleep 100'.
	(Delay forMilliseconds: 200) wait.
	session send: #[ 26 ].
	self waitForText: 'Stopped'.
	self type: 'kill %1; wait; echo gone'.
	self waitFor: [ self screen lines includes: 'gone' ]
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testEnvironmentDoesNotLeakTheLibraryPath [

	self shell.
	self type: 'echo "[$TERM][$LD_LIBRARY_PATH]"'.
	self waitFor: [ self screen lines includes: '[xterm-256color][]' ]
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testExitStatus [

	self start: #( '/bin/sh' '-c' 'echo last words; exit 7' ).
	self waitFor: [ session isRunning not ].
	self assert: session pty exitStatus equals: 7.
	self assert: (self screen includesSubstring: 'last words')
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testFullScreenHtop [

	('/usr/bin/htop' asFileReference) exists ifFalse: [ ^ self skip ].
	self start: #( '/usr/bin/htop' ).
	self waitForText: 'F10Quit'.
	self assert: session terminal isAlternateScreen.
	self assert: (self screen includesSubstring: 'PID').
	self assert: (self screen includesSubstring: 'Load average').
	session type: 'q'.
	self waitFor: [ session isRunning not ].
	self assert: session pty exitStatus equals: 0
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testFullScreenVim [

	| file |
	('/usr/bin/vim' asFileReference) exists ifFalse: [ ^ self skip ].
	file := FileReference newTempFilePrefix: 'ghostty-vim-' suffix: '.txt'.
	file ensureDelete.
	self start: { '/usr/bin/vim'. '-u'. 'NONE'. '-N'. '-n'. file fullName }.
	self waitFor: [ self screen lines anySatisfy: [ :line | line = '~' ] ].
	self assert: session terminal isAlternateScreen.
	session type: 'ihello from pharo'.
	self waitForText: '-- INSERT --'.
	self waitForText: 'hello from pharo'.
	session resizeColumns: 60 rows: 12 cellWidth: 8 cellHeight: 16.
	self waitFor: [ (self screen lines at: 12) beginsWith: '-- INSERT --' ].
	session send: (session terminal encodeKey: 120 modifiers: 0 text: '' unshifted: 0).
	self waitFor: [ (self screen includesSubstring: 'INSERT') not ].
	self type: ':wq'.
	self waitFor: [ session isRunning not ].
	self assert: file contents trimRight equals: 'hello from pharo'.
	file ensureDelete
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testLongPasteArrivesWhole [
	"More than the kernel's input queue takes at once."

	self start: #( '/bin/sh' '-c' 'stty raw -echo; echo go; head -c 100000 | md5sum' ).
	self waitForText: 'go'.
	session send: (ByteArray new: 100000 withAll: 97).
	self waitForText: '1af6d6f2f682f76f80e606aeaaee1680'
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testManyLinesOfOutput [

	self shell.
	self type: 'seq 1 200000; echo done'.
	self waitFor: [ self screen lines includes: 'done' ].
	self assert: (self screen lines includes: '200000').
	self assert: session bytesRead > 1000000
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testNothingOfTheVMIsInherited [
	"Neither its descriptors nor its ignored signals: with SIGINT ignored, Ctrl-C would do nothing."

	| proc status |
	self start: #( '/bin/sleep' '100' ).
	proc := '/proc/' , session pty pid printString.
	self waitFor: [ (proc , '/cmdline') asFileReference contents beginsWith: '/bin/sleep' ].
	status := (proc , '/status') asFileReference contents lines.
	#( 'SigIgn:' 'SigBlk:' ) do: [ :name |
		self assert: ((status detect: [ :line | line beginsWith: name ]) allButFirst: 7) trimBoth equals: '0000000000000000' ].
	self assert: ((proc , '/fd') asFileReference children collect: [ :each | each basename ]) asSet equals: #( '0' '1' '2' ) asSet
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testResizeReachesTheProgram [

	self shell.
	self type: 'stty size'.
	self waitFor: [ self screen lines includes: '24 80' ].
	self type: 'trap "echo got \$((1+1))" WINCH; echo set'.
	self waitFor: [ self screen lines includes: 'set' ].
	session resizeColumns: 100 rows: 30 cellWidth: 8 cellHeight: 16.
	self waitFor: [ self screen includesSubstring: 'got 2' ].
	self type: 'stty size; tput cols'.
	self waitFor: [ (self screen lines includes: '30 100') and: [ self screen lines includes: '100' ] ]
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testUnicodeBothWays [

	self shell.
	self type: 'echo ' , (Character codePoint: 233) asString , (Character codePoint: 16r2500) asString , (Character codePoint: 16r4E2D) asString.
	self waitFor: [
		self screen lines includes: (String
				 with: (Character codePoint: 233)
				 with: (Character codePoint: 16r2500)
				 with: (Character codePoint: 16r4E2D)) ]
]
