Class {
	#name : 'BaselineOfGhosttyVT',
	#superclass : 'BaselineOf',
	#category : 'BaselineOfGhosttyVT',
	#package : 'BaselineOfGhosttyVT'
}

{ #category : 'baselines' }
BaselineOfGhosttyVT >> baseline: spec [

	<baseline>
	spec for: #common do: [
		spec
			package: 'GhosttyVT-Core';
			package: 'GhosttyVT-Morphic' with: [ spec requires: #( 'GhosttyVT-Core' ) ];
			package: 'GhosttyVT-Tests' with: [ spec requires: #( 'GhosttyVT-Morphic' ) ].
		spec
			group: 'default' with: #( 'GhosttyVT-Core' 'GhosttyVT-Morphic' );
			group: 'tests' with: #( 'default' 'GhosttyVT-Tests' ) ]
]
