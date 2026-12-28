| dir settled |
dir := (OSEnvironment current at: 'GHOSTTY_ST') asFileReference.
Metacello new baseline: 'GhosttyVT'; repository: 'tonel://' , dir fullName; load: #( 'tests' ).
#( GhosttyVTPrimitives GhosttyVTTerminal GhosttyVTPty GhosttyVTSession GhosttyVTMorph GhosttyVTPainter GhosttyVTFont ) do: [ :n | (Smalltalk globals includesKey: n) ifFalse: [ self error: n ] ].
"The new entry of the world menu makes Pharo replace the menu bar in the next world cycle. Saved in the middle of that, the image shows two."
settled := Semaphore new. self currentWorld defer: [ settled signal ]. settled waitTimeoutSeconds: 10.
Stdio stdout << 'LOADED'; lf.
