"
libtty, the small library the Pharo VM ships (src/tty/tty.c) to start a process that has a pseudo-terminal as its controlling terminal.
"
Class {
	#name : 'GhosttyVTLibTTY',
	#superclass : 'FFILibrary',
	#category : 'GhosttyVT-Core-FFI',
	#package : 'GhosttyVT-Core',
	#tag : 'FFI'
}

{ #category : 'primitives' }
GhosttyVTLibTTY >> spawn: fd path: path arguments: argv environment: envp [

	^ self ffiCall: #( int tty_spawn ( int fd , void* path , void* argv , void* envp ) )
]

{ #category : 'accessing - platform' }
GhosttyVTLibTTY >> unix64LibraryName [
	"Prefer the library next to the running VM."

	| file |
	file := Smalltalk vm binary parent / 'libtty.so'.
	file exists ifTrue: [ ^ file fullName ].
	^ FFIUnix64LibraryFinder findAnyLibrary: #( 'libtty.so' )
]
