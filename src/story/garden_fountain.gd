class_name GardenFountain
extends RefCounted
## The same six animated water globes wherever the garden is shown.

const WATER := preload("res://src/story/fountain_water.gdshader")


static func globes(garden: Node3D) -> Array[MeshInstance3D]:
	var drops: Array[MeshInstance3D] = []
	var fountain := garden.find_child("fountain", true, false) as Node3D
	var water := ShaderMaterial.new()
	water.shader = WATER
	for globe: MeshInstance3D in fountain.get_children():
		globe.material_override = water
		globe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		drops.append(globe)
	return drops


static func advance(drops: Array[MeshInstance3D], seconds: float) -> void:
	for i in drops.size():
		var time := fmod(seconds * .42 + float(i) / drops.size(), 1.0)
		var rise := 4.0 * time * (1.0 - time)
		var sway := sin(TAU * time)
		drops[i].position = Vector3(2.82 * rise - .81 * sway, 6.15 * rise, -1.78 * rise + 1.10 * sway)
		var wobble := .13 * sin(4.0 * TAU * time)
		drops[i].scale = Vector3(1.0 + wobble, 1.0 - wobble, 1.0 + wobble) * (1.5 * maxf(.01, smoothstep(.0, .24, rise)))
