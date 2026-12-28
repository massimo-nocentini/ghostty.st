"
The few libc functions a pseudo-terminal needs (Linux constants).
"
Class {
	#name : 'GhosttyVTPosix',
	#superclass : 'FFILibrary',
	#category : 'GhosttyVT-Core-FFI',
	#package : 'GhosttyVT-Core',
	#tag : 'FFI'
}

{ #category : 'primitives' }
GhosttyVTPosix >> close: fd [

	^ self ffiCall: #( int close ( int fd ) )
]

{ #category : 'primitives' }
GhosttyVTPosix >> fcntl: fd command: command argument: argument [

	^ self ffiCall: #( int fcntl ( int fd , int command , int argument ) ) fixedArgumentCount: 2
]

{ #category : 'primitives' }
GhosttyVTPosix >> grantpt: fd [

	^ self ffiCall: #( int grantpt ( int fd ) )
]

{ #category : 'primitives' }
GhosttyVTPosix >> ioctl: fd request: request argument: aByteArray [

	^ self ffiCall: #( int ioctl ( int fd , ulong request , void* aByteArray ) ) fixedArgumentCount: 2
]

{ #category : 'primitives' }
GhosttyVTPosix >> kill: pid signal: signal [

	^ self ffiCall: #( int kill ( int pid , int signal ) )
]

{ #category : 'primitives' }
GhosttyVTPosix >> openpt: flags [

	^ self ffiCall: #( int posix_openpt ( int flags ) )
]

{ #category : 'primitives' }
GhosttyVTPosix >> read: fd into: buffer size: size [

	^ self ffiCall: #( long read ( int fd , void* buffer , ulong size ) )
]

{ #category : 'accessing - platform' }
GhosttyVTPosix >> unix64LibraryName [

	^ 'libc.so.6'
]

{ #category : 'primitives' }
GhosttyVTPosix >> unlockpt: fd [

	^ self ffiCall: #( int unlockpt ( int fd ) )
]

{ #category : 'primitives' }
GhosttyVTPosix >> waitpid: pid status: status options: options [

	^ self ffiCall: #( int waitpid ( int pid , void* status , int options ) )
]

{ #category : 'primitives' }
GhosttyVTPosix >> write: fd from: buffer size: size [

	^ self ffiCall: #( long write ( int fd , void* buffer , ulong size ) )
]
