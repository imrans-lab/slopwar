class_name Explosion
extends Node3D
## A visual breakup. Only the real ship and weapons take part in the round rules.

const WRECKS: Array[PackedScene] = [
	preload("res://assets/generated/ship_a_wreck.glb"),
	preload("res://assets/generated/ship_b_wreck.glb"),
	preload("res://assets/generated/ship_c_wreck.glb"),
]
const SPARKS := 9
const OLD_SHARDS := 70
const FLASH := .65

var _pieces: Array[Piece] = []
var _sparks: Array[Piece] = []
var _pod: Node3D
var _pod_body: GravityWell.Body
var _well: GravityWell
var _wave := ShaderMaterial.new()
var _flash := MeshInstance3D.new()
var _light := OmniLight3D.new()
var _spark_paint := StandardMaterial3D.new()
var _age := 0.0


class Piece:
	extends RefCounted
	var view: MeshInstance3D
	var offset: Vector3
	var body: GravityWell.Body
	var frame := Basis.IDENTITY
	var spin := Vector3.ZERO
	var lift := 0.0
	var hot: Dictionary[StandardMaterial3D, float] = {}

	func _init(mesh: MeshInstance3D) -> void:
		view = mesh
		offset = mesh.position

	func advance(well: GravityWell, delta: float) -> void:
		well.advance(body, delta)
		view.position = Field.to_scene(body.position) + Vector3.UP * (offset.y + lift * minf(body.clock, 1.0))
		view.basis = frame * Basis.from_euler(spin * body.clock)
		view.visible = well.rate(body.position) > .02
		for paint in hot:
			paint.emission_energy_multiplier = hot[paint] * exp(-body.clock * 1.8)


func prepare(kind: ShipProfile.Kind, colour: Color, glow: Color, violet := false) -> void:
	hide()
	var wreck := WRECKS[kind].instantiate() as Node3D
	add_child(wreck)
	for mesh: MeshInstance3D in wreck.find_children("*", "MeshInstance3D", true, false):
		var piece := Piece.new(mesh)
		_pieces.append(piece)
		_cool_surfaces(piece, glow, violet)
	_pod = Ship.PODS[kind].instantiate() as Node3D
	add_child(_pod)

	_spark_paint.albedo_color = colour
	_spark_paint.metallic = .4
	_spark_paint.emission_enabled = true
	_spark_paint.emission = glow
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	box.material = _spark_paint
	for i in SPARKS:
		var mesh := MeshInstance3D.new()
		mesh.mesh = box
		add_child(mesh)
		_sparks.append(Piece.new(mesh))

	_wave.shader = preload("res://src/effects/ripple.gdshader")
	_wave.set_shader_parameter("colour", glow)
	var quad := QuadMesh.new()
	quad.size = Vector2(7.0, 7.0)
	quad.material = _wave
	_flash.mesh = quad
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.rotation.x = -PI / 2.0
	add_child(_flash)
	_light.light_color = glow
	_light.omni_range = 8.0
	_light.light_energy = 0.0
	add_child(_light)


func _cool_surfaces(piece: Piece, glow: Color, violet: bool) -> void:
	for i in piece.view.mesh.get_surface_count():
		var original := piece.view.mesh.surface_get_material(i) as StandardMaterial3D
		var fracture := original.resource_name == "fracture"
		if not fracture and not original.emission_enabled and not violet:
			continue
		var paint := original.duplicate() as StandardMaterial3D
		if violet:
			var core := original.resource_name == "core"
			paint.albedo_color = Ship.violet_manta_colour(paint.albedo_color, core)
			paint.emission = Ship.violet_manta_colour(paint.emission, core)
		if fracture:
			paint.emission_enabled = true
			paint.emission = glow
			paint.emission_energy_multiplier = 5.0
		if paint.emission_enabled:
			piece.hot[paint] = paint.emission_energy_multiplier
		piece.view.set_surface_override_material(i, paint)


func warm() -> void:
	position.x = Field.SIZE.x
	_wave.set_shader_parameter("age", 1.0)
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		RenderingServer.instance_set_ignore_culling(mesh.get_instance(), true)
	show()


func launch(well: GravityWell, ship: ShipState, dice: RandomNumberGenerator) -> void:
	_well = well
	var frame := Basis.looking_at(Field.to_scene(ship.nose()))
	for i in _pieces.size():
		var piece := _pieces[i]
		var offset := frame * piece.offset * Ship.SCALE
		var drift := Vector2(offset.x, offset.z)
		var kick := drift.normalized() * (1.35 + .22 * i)
		piece.body = GravityWell.Body.new(ship.body.position + drift, ship.body.velocity + kick)
		piece.offset = offset
		piece.frame = frame.scaled(Vector3.ONE * Ship.SCALE)
		piece.spin = Vector3(.20 + .11 * i, -.54 + .36 * i, -.26 + .17 * i)
		piece.lift = .20 * (i - 1)

	# The old 70 shards used these draws in this order. Later hyperspace exits share the same dice.
	for i in OLD_SHARDS:
		var kick := Vector2.from_angle(dice.randf_range(0.0, TAU)) * (0.6 + 4.2 * dice.randf() ** 1.6)
		var size := dice.randf() ** 3.0
		var spin := Vector3(dice.randf_range(-7, 7), dice.randf_range(-7, 7), dice.randf_range(-7, 7))
		var lift := dice.randf_range(-0.9, 0.9)
		if i >= SPARKS:
			continue
		var spark := _sparks[i]
		spark.body = GravityWell.Body.new(ship.body.position + kick * .12, ship.body.velocity * .8 + kick)
		spark.frame = Basis.from_scale(Vector3(.045 + .15 * size, .035 + .08 * size, .06 + .21 * size))
		spark.spin = spin
		spark.lift = lift
	_launch_pod(ship)
	_flash.position = Field.to_scene(ship.body.position) + Vector3.UP * 1.5
	_light.position = _flash.position
	show()


func _launch_pod(ship: ShipState) -> void:
	var aim := ship.nose().orthogonal()
	var at := ship.body.position
	var velocity := ship.body.velocity + aim * 4.0
	if _well.horizon > 0.0:
		aim = at.normalized()
		var across := aim.orthogonal()
		# Clear the hole under its own momentum, while inheriting sideways drift and feeling gravity.
		var escape := sqrt(2.0 * _well.strength / (at.length() + .55))
		velocity = aim * maxf(escape * 1.15, ship.body.velocity.dot(aim) + 4.0)
		velocity += across * ship.body.velocity.dot(across) * .35
	_pod_body = GravityWell.Body.new(at + aim * .55, velocity)
	_pod.basis = Basis.looking_at(Field.to_scene(aim))


func advance(delta: float) -> void:
	if _well == null:
		return
	_age += delta
	var flash := minf(_age / FLASH, 1.0)
	_flash.visible = flash < 1.0
	_wave.set_shader_parameter("age", flash)
	_light.light_energy = 10.0 * (1.0 - flash) ** 2.0
	_spark_paint.emission_energy_multiplier = 5.0 * exp(-_age * 5.0)
	for piece in _pieces:
		piece.advance(_well, delta)
	for spark in _sparks:
		spark.advance(_well, delta)
	_well.advance(_pod_body, delta)
	_pod.position = Field.to_scene(_pod_body.position) + Vector3.UP * .18
	if not _pod_body.velocity.is_zero_approx():
		_pod.basis = Basis.looking_at(Field.to_scene(_pod_body.velocity))
