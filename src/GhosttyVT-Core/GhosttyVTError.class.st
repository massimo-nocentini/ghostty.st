"
A primitive of the GhosttyPlugin failed, or answered that something cannot be done.

`operation` is the name of the primitive. `reason` is the VM's error code (a Symbol, such as `#'not found'` for a stale handle), or the negative number that the primitive answered.
"
Class {
	#name : 'GhosttyVTError',
	#superclass : 'Error',
	#instVars : [
		'operation',
		'reason'
	],
	#category : 'GhosttyVT-Core-Plugin',
	#package : 'GhosttyVT-Core',
	#tag : 'Plugin'
}

{ #category : 'signaling' }
GhosttyVTError class >> signalOperation: aString reason: anObject message: message [

	^ self new
		  setOperation: aString reason: anObject;
		  signal: message
]

{ #category : 'testing' }
GhosttyVTError >> isStaleHandle [
	"Also after the image was started again or forked: the handles belong to the VM that made them."

	^ reason = #'not found'
]

{ #category : 'accessing' }
GhosttyVTError >> operation [

	^ operation
]

{ #category : 'accessing' }
GhosttyVTError >> reason [

	^ reason
]

{ #category : 'initialization' }
GhosttyVTError >> setOperation: aString reason: anObject [

	operation := aString.
	reason := anObject
]
