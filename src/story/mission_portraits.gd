class_name MissionPortraits
extends Resource
## Each speaker owns only the expressions drawn for them.

@export var ops: Dictionary[MissionLines.Face, Texture2D] = {}
@export var nav: Dictionary[MissionLines.Face, Texture2D] = {}
@export var fugitive: Dictionary[MissionLines.Face, Texture2D] = {}
@export var kid: Dictionary[MissionLines.Face, Texture2D] = {}
@export var gardener: Dictionary[MissionLines.Face, Texture2D] = {}
@export var rival: Dictionary[MissionLines.Face, Texture2D] = {}


func face_for(speaker: MissionLines.Speaker, expression: MissionLines.Face) -> Texture2D:
	var faces: Dictionary[MissionLines.Face, Texture2D] = {}
	match speaker:
		MissionLines.Speaker.OPS: faces = ops
		MissionLines.Speaker.NAV: faces = nav
		MissionLines.Speaker.FUGITIVE: faces = fugitive
		MissionLines.Speaker.KID: faces = kid
		MissionLines.Speaker.GARDENER: faces = gardener
		MissionLines.Speaker.RIVAL: faces = rival
	if faces.has(expression):
		var portrait: Texture2D = faces[expression]
		if portrait != null:
			return portrait
	var message := "Missing portrait for %s (%s)" % [
		MissionLines.Speaker.find_key(speaker), MissionLines.Face.find_key(expression)]
	push_error(message)
	assert(false, message)
	return null
