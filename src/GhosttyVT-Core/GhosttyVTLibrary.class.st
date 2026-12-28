"
The C helper `libghosttypharo.so` (helper/pgt.c), which batches the calls to libghostty-vt.

It is looked up in the directory named by the environment variable GHOSTTY_PHARO_HELPER, then where uFFI looks for libraries.
"
Class {
	#name : 'GhosttyVTLibrary',
	#superclass : 'FFILibrary',
	#category : 'GhosttyVT-Core-FFI',
	#package : 'GhosttyVT-Core',
	#tag : 'FFI'
}

{ #category : 'primitives' }
GhosttyVTLibrary >> abiVersion [

	^ self ffiCall: #( int pgt_abi_version () )
]

{ #category : 'primitives' }
GhosttyVTLibrary >> feed: handle bytes: aByteArray size: size [

	^ self ffiCall: #( void pgt_feed ( void* handle , void* aByteArray , uint64 size ) )
]

{ #category : 'primitives' }
GhosttyVTLibrary >> focus: handle gained: gained into: buffer size: size [

	^ self ffiCall: #( int pgt_focus ( void* handle , int gained , void* buffer , uint32 size ) )
]

{ #category : 'primitives' }
GhosttyVTLibrary >> frame: handle header: header grid: grid words: words rows: rows count: count clusters: clusters size: size [

	^ self ffiCall: #( int pgt_frame ( void* handle , void* header , void* grid , uint32 words , void* rows , uint32 count , void* clusters , uint32 size ) )
]

{ #category : 'primitives' }
GhosttyVTLibrary >> free: handle [

	^ self ffiCall: #( void pgt_free ( void* handle ) )
]

{ #category : 'primitives' }
GhosttyVTLibrary >> isHeld: handle [

	^ self ffiCall: #( int pgt_is_held ( void* handle ) )
]

{ #category : 'primitives' }
GhosttyVTLibrary >> key: handle action: action key: key mods: mods consumed: consumed text: text size: textSize unshifted: unshifted into: buffer size: size [

	^ self ffiCall: #( int pgt_key ( void* handle , int action , int key , uint32 mods , uint32 consumed , void* text , uint32 textSize , uint32 unshifted , void* buffer , uint32 size ) )
]

{ #category : 'primitives' }
GhosttyVTLibrary >> mouse: handle action: action button: button mods: mods pressed: pressed x: x y: y into: buffer size: size [

	^ self ffiCall: #( int pgt_mouse ( void* handle , int action , int button , uint32 mods , int pressed , float x , float y , void* buffer , uint32 size ) )
]

{ #category : 'primitives' }
GhosttyVTLibrary >> newColumns: columns rows: rows cellWidth: width cellHeight: height scrollback: bytes [

	^ self ffiCall: #( void* pgt_new ( uint32 columns , uint32 rows , uint32 width , uint32 height , uint64 bytes ) )
]

{ #category : 'primitives' }
GhosttyVTLibrary >> paste: handle text: text size: textSize into: buffer size: size [

	^ self ffiCall: #( int pgt_paste ( void* handle , void* text , uint32 textSize , void* buffer , uint32 size ) )
]

{ #category : 'primitives' }
GhosttyVTLibrary >> resize: handle columns: columns rows: rows cellWidth: width cellHeight: height [

	^ self ffiCall: #( int pgt_resize ( void* handle , uint32 columns , uint32 rows , uint32 width , uint32 height ) )
]

{ #category : 'primitives' }
GhosttyVTLibrary >> scroll: handle by: delta [

	^ self ffiCall: #( int pgt_scroll ( void* handle , int64 delta ) )
]

{ #category : 'primitives' }
GhosttyVTLibrary >> scrollToBottom: handle [

	^ self ffiCall: #( int pgt_scroll_to_bottom ( void* handle ) )
]

{ #category : 'primitives' }
GhosttyVTLibrary >> setColors: handle foreground: foreground background: background [

	^ self ffiCall: #( int pgt_set_colors ( void* handle , uint32 foreground , uint32 background ) )
]

{ #category : 'primitives' }
GhosttyVTLibrary >> takeReply: handle into: buffer size: size [

	^ self ffiCall: #( int pgt_take_reply ( void* handle , void* buffer , uint32 size ) )
]

{ #category : 'primitives' }
GhosttyVTLibrary >> title: handle into: buffer size: size [

	^ self ffiCall: #( int pgt_title ( void* handle , void* buffer , uint32 size ) )
]

{ #category : 'accessing - platform' }
GhosttyVTLibrary >> unix64LibraryName [

	| name |
	name := 'libghosttypharo.so'.
	(OSEnvironment current at: 'GHOSTTY_PHARO_HELPER' ifAbsent: [ nil ]) ifNotNil: [ :directory |
		| file |
		file := directory asFileReference / name.
		file exists ifTrue: [ ^ file fullName ] ].
	^ FFIUnix64LibraryFinder findAnyLibrary: { name }
]
