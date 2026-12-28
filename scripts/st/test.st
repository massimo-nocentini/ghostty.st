"Runs the suite, one line per test."
| out bad |
out := Stdio stdout. bad := 0.
out << Smalltalk vm version; lf.
{ GhosttyVTTerminalTest. GhosttyVTSessionTest. GhosttyVTPainterTest. GhosttyVTMorphTest. GhosttyVTFloodTest } do: [ :class |
	class testSelectors asSortedCollection do: [ :selector | | result ms |
		ms := [ result := (class selector: selector) run ] timeToRun asMilliSeconds.
		out << (result hasPassed ifTrue: [ 'ok    ' ] ifFalse: [ bad := bad + 1. 'FAIL  ' ]); << class name; << ' '; << selector; << ' '; << ms printString; << ' ms'; lf.
		result hasPassed ifFalse: [
			[ (class selector: selector) runCase ] on: Error, TestFailure do: [ :e | out << '      ' << e class name << ': ' << (e messageText ifNil: ['']) asString; lf.
				e signalerContext ifNotNil: [ :c | | ctx | ctx := c. 8 timesRepeat: [ ctx ifNotNil: [ out << '        ' << ctx printString; lf. ctx := ctx sender ] ] ]. e return ] ] ] ].
GhosttyVTFloodTest measurements do: [ :line | out << line; lf ].
out << (bad = 0 ifTrue: [ 'ALL PASSED' ] ifFalse: [ bad printString , ' FAILED' ]); lf.
Smalltalk exit: (bad = 0 ifTrue: [ 0 ] ifFalse: [ 1 ])
