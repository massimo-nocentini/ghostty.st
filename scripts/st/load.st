| dir |
dir := (OSEnvironment current at: 'GHOSTTY_ST') asFileReference.
Metacello new baseline: 'GhosttyVT'; repository: 'tonel://' , dir fullName; load: #( 'tests' ).
#( GhosttyVTLibrary GhosttyVTPosix GhosttyVTPty GhosttyVTSession GhosttyVTMorph GhosttyVTPainter ) do: [ :n | (Smalltalk globals includesKey: n) ifFalse: [ self error: n ] ].
Stdio stdout << 'LOADED'; lf.
