class_name HullSkin
extends RefCounted
## Gives an imported model the hull shader, which can redden, fade and be cut by a window.


## Swaps every material on the model and returns the new ones.
static func dress(model: Node3D) -> Array[ShaderMaterial]:
	var skins: Array[ShaderMaterial] = []
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if part.name == "Lamp":
			continue
		var old := part.mesh.surface_get_material(0) as BaseMaterial3D
		var skin := ShaderMaterial.new()
		skin.shader = preload("res://src/effects/hull.gdshader")
		skin.set_shader_parameter("colour", old.albedo_color)
		skin.set_shader_parameter("metal", old.metallic)
		skin.set_shader_parameter("rough", old.roughness)
		skin.set_shader_parameter("coat", old.clearcoat if old.clearcoat_enabled else 0.0)
		if old.emission_enabled:
			skin.set_shader_parameter("glow", old.emission)
			skin.set_shader_parameter("glow_energy", old.emission_energy_multiplier)
		part.material_override = skin
		skins.append(skin)
	return skins


## Both run from 0 to 1.
static func redshift(skins: Array[ShaderMaterial], shift: float, fade: float) -> void:
	for skin in skins:
		skin.set_shader_parameter("shift", shift)
		skin.set_shader_parameter("fade", fade)
