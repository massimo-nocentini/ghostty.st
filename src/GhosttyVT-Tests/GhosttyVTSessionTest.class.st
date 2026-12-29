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
GhosttyVTSessionTest >> commandOf: pid [
	"Empty when there is no such process. Without /proc, as on macOS, ps knows."

	| ps |
	'/proc/self/comm' asFileReference exists ifTrue: [
		^ [ ('/proc/' , pid asString , '/comm') asFileReference contents trimBoth ] on: FileException do: [ '' ] ].
	ps := GhosttyVTSession run: { '/bin/ps'. '-o'. 'comm='. '-p'. pid asString } columns: 80 rows: 24.
	^ [
	  self waitFor: [ ps isRunning not ].
	  ps updateFrame.
	  ((ps terminal lineAt: 0) trimBoth splitOn: $/) last ] ensure: [ ps close ]
]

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
	self waitFor: [ (self commandOf: pid) = 'sleep' ].
	session close.
	self waitFor: [ session pty checkExit ].
	self assert: session pty signal equals: 1.
	self assertEmpty: (self commandOf: pid).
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
GhosttyVTSessionTest >> testEndIsSeenWhileAJobHoldsTheTerminal [
	"The hangup at the end of the shell must not end the job: then the terminal would be free."

	| job |
	self start: #( '/bin/sh' '-c' 'trap "" HUP; sleep 100 & echo job $!; sleep 0.3; exit 5' ).
	self waitFor: [ self screen lines first beginsWith: 'job ' ].
	job := (self screen lines first allButFirst: 4) trimBoth.
	[
	self waitFor: [ session isRunning not ].
	self assert: session pty exitStatus equals: 5.
	self assert: (self commandOf: job) equals: 'sleep' ] ensure: [
		(GhosttyVTSession run: { '/bin/kill'. job } columns: 80 rows: 24) in: [ :kill |
			self waitFor: [ kill isRunning not ].
			kill close ] ]
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testEndIsSeenWithoutOutput [

	self start: #( '/bin/sh' '-c' 'sleep 0.1; exit 3' ).
	self waitFor: [ session isRunning not ].
	self assert: session pty exitStatus equals: 3.
	self assert: session bytesRead equals: 0
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testEnvironmentDoesNotLeakTheLibraryPath [

	self shell.
	self type: 'echo "[$TERM][$LD_LIBRARY_PATH]"'.
	self waitFor: [ self screen lines includes: '[xterm-256color][]' ]
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testErrorInATurnStopsNoOther [
	"It leaves its process in a debugger, which is not closed yet."

	| stopped process |
	stopped := Semaphore new.
	process := [
	           [ GhosttyVTSession turn: [ self error: 'in the turn' ] ] on: Error do: [
		           stopped signal.
		           Processor activeProcess suspend ] ] forkAt: Processor userSchedulingPriority + 1.
	[
	self deny: (stopped waitTimeoutSeconds: 5).
	self start: #( '/bin/sh' '-c' 'echo works; exit 3' ).
	self waitFor: [ session isRunning not ].
	self assert: self screen trimRight equals: 'works' ] ensure: [ process terminate ]
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testExitStatus [

	self start: #( '/bin/sh' '-c' 'echo last words; exit 7' ).
	self waitFor: [ session isRunning not ].
	self assert: session pty exitStatus equals: 7.
	self assert: (self screen includesSubstring: 'last words')
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testFailedStartsLeaveNothing [

	| live registered |
	"the programs of other tests may still be ending"
	self waitFor: [ (GhosttyVTPrimitives primInfo last at: 4) = 0 ].
	live := GhosttyVTPrimitives primInfo last.
	registered := ExternalSemaphoreTable externalObjects count: [ :each | each notNil ].
	100 timesRepeat: [ self should: [ self start: #( '/no/such/program' ) ] raise: GhosttyVTError ].
	self start: #( '/bin/sh' '-c' 'exit 6' ).
	self waitFor: [ session isRunning not ].
	self assert: session pty exitStatus equals: 6.
	session close.
	self assert: GhosttyVTPrimitives primInfo last equals: live.
	self assert: (ExternalSemaphoreTable externalObjects count: [ :each | each notNil ]) equals: registered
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
GhosttyVTSessionTest >> testHangupThatIsIgnored [
	"The program is killed after 2 seconds."

	| pty |
	self start: #( '/bin/sh' '-c' 'trap "" HUP; echo up; while :; do sleep 0.1; done' ).
	self waitForText: 'up'.
	pty := session pty.
	session close.
	session := nil.
	(Delay forMilliseconds: 500) wait.
	self deny: pty checkExit.
	(Delay forMilliseconds: 2500) wait.
	self assert: pty checkExit.
	self assert: pty signal equals: 9
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testHomeThatCannotBeUsed [
	"The program starts in / then."

	#( '/no/such/home' '/etc/passwd' '' ) do: [ :home |
		session := GhosttyVTSession new
			           run: #( '/bin/pwd' )
			           environment: (Dictionary with: 'HOME' -> home)
			           columns: 80
			           rows: 24
			           cellWidth: 8
			           cellHeight: 16.
		self waitFor: [ session isRunning not ].
		self assert: self screen trimRight equals: '/'.
		session close ].
	session := nil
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
		(Time millisecondsSince: start) > 8000 ifTrue: [ ^ self fail: 'Timeout. Screen: ' , (session ifNil: [ '' ] ifNotNil: [ self screen trimRight ]) ].
		(Delay forMilliseconds: 20) wait ]
]

{ #category : 'private' }
GhosttyVTSessionTest >> waitForText: aString [

	self waitFor: [ self screen includesSubstring: aString ]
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
GhosttyVTSessionTest >> testLongRepeatShowsItsProgress [
	"One sequence that takes many pumps, letters inserted into long rows: the screen changes while no byte is counted."

	| seen |
	session := GhosttyVTSession run: #( '/bin/bash' '-c' 'echo up; read x; printf "\033[4ha\033[65535b"; exec sleep 100' ) columns: 400 rows: 24.
	self waitForText: 'up'.
	seen := OrderedCollection new.
	session onOutput: [ seen add: session bytesRead ].
	session type: String cr.
	self waitFor: [ seen size > seen asSet size ]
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
GhosttyVTSessionTest >> testMissingPluginIsAnError [

	GhosttyVTPrimitives testHook: #pluginMissing.
	[
	self deny: GhosttyVTPrimitives isAvailable.
	self should: [ self start: #( '/bin/sh' ) ] raise: GhosttyVTUnavailable.
	self
		should: [
			GhosttyVTPty
				spawn: #( '/bin/sh' )
				environment: Dictionary new
				columns: 80
				rows: 24 ]
		raise: GhosttyVTUnavailable ] ensure: [ GhosttyVTPrimitives testHook: nil ].
	self assert: GhosttyVTPrimitives isAvailable
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testNothingOfTheVMIsInherited [
	"Neither its descriptors nor its ignored signals: with SIGINT ignored, Ctrl-C would do nothing. (Without /proc only the plugin's own tests look.)"

	| proc status |
	'/proc/self/status' asFileReference exists ifFalse: [ ^ self skip ].
	self start: #( '/bin/sleep' '100' ).
	proc := '/proc/' , session pty pid printString.
	self waitFor: [ (proc , '/cmdline') asFileReference contents beginsWith: '/bin/sleep' ].
	status := (proc , '/status') asFileReference contents lines.
	#( 'SigIgn:' 'SigBlk:' ) do: [ :name |
		self assert: ((status detect: [ :line | line beginsWith: name ]) allButFirst: 7) trimBoth equals: '0000000000000000' ].
	"the dynamic loader of the program itself opens the C library for a moment; an inherited descriptor would stay"
	self waitFor: [ ((proc , '/fd') asFileReference children collect: [ :each | each basename ]) asSet = #( '0' '1' '2' ) asSet ]
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testOutputArrivesWhileTheImageIsBusy [
	"The aio of the VM is polled then too."

	| busy |
	busy := [ [ 10 factorial ] repeat ] forkAt: Processor userBackgroundPriority - 10.
	[
	self start: #( '/bin/sh' '-c' 'for i in 1 2 3 4 5; do sleep 0.05; echo line $i; done; exit 4' ).
	self waitFor: [ session isRunning not ].
	self assert: (self screen includesSubstring: 'line 5').
	self assert: session pty exitStatus equals: 4 ] ensure: [ busy terminate ]
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testProgramThatCannotBeStarted [

	{
		('/no/such/program' -> 'No such file or directory').
		('/etc/passwd' -> 'Permission denied') } do: [ :each |
		[
		self start: { each key }.
		self fail: 'started' ]
			on: GhosttyVTError
			do: [ :error |
				self assert: error operation equals: 'primitivePtySpawn'.
				self assert: (error messageText includesSubstring: each key).
				self assert: (error messageText includesSubstring: each value) ] ]
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testQueriesAreAnswered [

	self start: #( '/bin/sh' '-c' 'stty raw -echo; printf "ab\033[6n"; exec cat -v' ).
	self waitForText: '^[[1;3R'
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testReaperThatIsTerminated [
	"As SUnit does with the processes that a test leaves."

	| live pid |
	self waitFor: [ (GhosttyVTPrimitives primInfo last at: 2) = 0 ].
	live := GhosttyVTPrimitives primInfo last at: 2.
	self start: #( '/bin/sh' '-c' 'trap "" HUP; echo up; sleep 1' ).
	self waitForText: 'up'.
	pid := session pty pid.
	session close.
	session := nil.
	self assert: (GhosttyVTPrimitives primInfo last at: 2) equals: live + 1.
	(Process allInstances detect: [ :each | each isTerminated not and: [ each name = ('GhosttyVT reaper of ' , pid printString) ] ]) terminate.
	self assert: (GhosttyVTPrimitives primInfo last at: 2) equals: live
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testResizeIsReportedWhenAsked [
	"By the terminal itself, mode 2048: only a pump sends the report."

	self start: #( '/bin/sh' '-c' 'stty raw -echo; printf "\033[?2048hup"; exec cat -v' ).
	self waitForText: 'up'.
	session resizeColumns: 100 rows: 30 cellWidth: 8 cellHeight: 16.
	self waitForText: '^[[48;30;100;'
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
GhosttyVTSessionTest >> testStaleHandleIsAnError [

	| handle |
	self start: #( '/bin/sleep' '100' ).
	handle := session terminal handle.
	session close.
	[
	GhosttyVTPrimitives primTerminalIsHeld: handle.
	self fail: 'no error' ]
		on: GhosttyVTError
		do: [ :error | self assert: error isStaleHandle ]
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testStatusIsKnownAfterClose [

	| pty |
	self start: #( '/bin/sh' '-c' 'exit 9' ).
	self waitFor: [ session isRunning not ].
	pty := session pty.
	session close.
	session := nil.
	self deny: pty isOpen.
	self assert: pty checkExit.
	self assert: pty exitStatus equals: 9.
	self assert: pty signal isNil.
	pty write: #[ 97 ].
	pty close
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testStoppedProcessStopsNoOther [
	"The user interrupt suspends the process it finds and opens a debugger on it, at any point of its loop."

	| flood process stopped |
	flood := GhosttyVTSession run: #( '/usr/bin/yes' ) columns: 80 rows: 24.
	[
	self start: #( '/bin/cat' ).
	process := flood instVarNamed: #process.
	stopped := Semaphore new.
	1 to: 60 do: [ :i |
		| before start |
		[
		(Delay forMilliseconds: i \\ 7) wait.
		i \\ 5 timesRepeat: [ Processor yield ].
		"for a moment while its priority changes; the user interrupt does not find it then"
		[ process isSuspended ] whileTrue: [ (Delay forMilliseconds: 1) wait ].
		process suspend.
		stopped signal ] forkAt: (i odd ifTrue: [ Processor lowIOPriority ] ifFalse: [ Processor userSchedulingPriority + 1 ]).
		stopped wait.
		before := session bytesRead.
		start := Time millisecondClockValue.
		session type: 'x'.
		[ session bytesRead > before or: [ (Time millisecondsSince: start) > 2000 ] ] whileFalse: [ (Delay forMilliseconds: 1) wait ].
		self assert: session bytesRead > before.
		"what the user interface does with the stopped one"
		flood updateFrame.
		flood type: 'x'.
		process resume ] ] ensure: [ flood close ]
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

{ #category : 'tests' }
GhosttyVTSessionTest >> testUseWhileItIsClosed [
	"By processes of other priorities: what comes too late does nothing."

	| errors |
	errors := OrderedCollection new.
	100 timesRepeat: [
		self start: #( '/bin/cat' ).
		#( 30 40 45 ) do: [ :priority |
			| used |
			used := session.
			[
			[
			50 timesRepeat: [
				used type: 'x'.
				used updateFrame.
				used resizeColumns: 70 rows: 20 cellWidth: 8 cellHeight: 16.
				Processor yield ] ] on: Error do: [ :error | errors add: error messageText ] ] forkAt: priority ].
		(Delay forMilliseconds: 1) wait.
		session close ].
	session
		type: 'x';
		updateFrame;
		resizeColumns: 70 rows: 20 cellWidth: 8 cellHeight: 16.
	self assertEmpty: errors
]

{ #category : 'tests' }
GhosttyVTSessionTest >> testWithoutDescriptorForTheEnd [
	"As on a Linux before 5.3."

	| name |
	name := 'PHARO_GHOSTTY_NO_PIDFD'.
	OSEnvironment current at: name put: '1'.
	[
	self testEndIsSeenWithoutOutput.
	session close.
	self testEndIsSeenWhileAJobHoldsTheTerminal.
	session close.
	self testCloseHangsUpAndReaps ] ensure: [ OSEnvironment current removeKey: name ]
]
