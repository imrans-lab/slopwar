class_name Explosion
extends Node3D
## A ship breaking up. The pieces are real bodies, so the black hole drags them in and slows them.

const PIECES := 70
const FLASH := 1.5

var _well: GravityWell
var _bodies: Array[GravityWell.Body] = []
var _shards: Array[MeshInstance3D] = []
var _spins: Array[Vector3] = []
var _heights: Array[float] = []
var _hot: Array[StandardMaterial3D] = []
var _wave := ShaderMaterial.new()
var _blast := MeshInstance3D.new()
var _light := OmniLight3D.new()
var _age := 0.0


func setup(well: GravityWell, ship: GravityWell.Body, colour: Color, glow: Color, dice: RandomNumberGenerator) -> void:
	_well = well
	for shade in 3:
		var paint := StandardMaterial3D.new()
		paint.albedo_color = colour
		paint.metallic = 0.4
		paint.emission_enabled = true
		paint.emission = glow.lerp(Color.WHITE, 0.15 * shade)
		_hot.append(paint)
	for i in PIECES:
		var kick := Vector2.from_angle(dice.randf_range(0.0, TAU)) * (0.6 + 4.2 * dice.randf() ** 1.6)
		_bodies.append(GravityWell.Body.new(ship.position + kick * 0.12, ship.velocity * 0.8 + kick))
		var box := BoxMesh.new()
		var large := dice.randf() ** 3.0
		box.size = Vector3(0.07 + 0.35 * large, 0.05 + 0.1 * large, 0.1 + 0.55 * large)
		box.material = _hot[i % 3]
		var shard := MeshInstance3D.new()
		shard.mesh = box
		add_child(shard)
		_shards.append(shard)
		_spins.append(Vector3(dice.randf_range(-7, 7), dice.randf_range(-7, 7), dice.randf_range(-7, 7)))
		_heights.append(dice.randf_range(-0.9, 0.9))
	_wave.shader = preload("res://src/effects/ripple.gdshader")
	_wave.set_shader_parameter("colour", glow)
	var quad := QuadMesh.new()
	quad.size = Vector2(15.0, 15.0)
	quad.material = _wave
	_blast.mesh = quad
	_blast.rotation.x = -PI / 2.0
	_light.light_color = glow
	_light.omni_range = 16.0
	for node: Node3D in [_blast, _light]:
		node.position = Vector3(ship.position.x, 1.5, ship.position.y)
		add_child(node)


func advance(delta: float) -> void:
	_age += delta
	var flash := _age / FLASH
	_blast.visible = flash < 1.0
	_wave.set_shader_parameter("age", flash)
	_light.light_energy = 14.0 * maxf(0.0, 1.0 - flash) ** 2.0
	for paint in _hot:
		paint.emission_energy_multiplier = 9.0 * exp(-_age * 1.1)
	for i in PIECES:
		var body := _bodies[i]
		_well.advance(body, delta)
		_shards[i].position = Vector3(body.position.x, _heights[i] * minf(body.clock, 1.0), body.position.y)
		_shards[i].rotation = _spins[i] * body.clock
		_shards[i].visible = _well.rate(body.position) > 0.02
