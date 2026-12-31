class_name OverworldPlaces
extends Node3D
## Quiet destinations use views, alongside the duel scene's existing background.

var _age := 0.0
var _garden_axis := Vector3(.20, .96, .22).normalized()
var _drops: Array[MeshInstance3D] = []

@onready var _camera: Camera3D = $Camera
@onready var _sun: MeshInstance3D = $Star
@onready var _companion: MeshInstance3D = $Companion
@onready var _belt: MultiMeshInstance3D = $Asteroids
@onready var _garden: Node3D = $Garden
@onready var _sunlight: ShaderMaterial = _sun.get_active_material(0) as ShaderMaterial
@onready var _companion_light: ShaderMaterial = _companion.material_override as ShaderMaterial
@onready var _cover: Node3D = _garden.find_child("undrilled", true, false) as Node3D


func _ready() -> void:
	(_garden.find_child("widened_bottom", true, false) as Node3D).hide()
	(_garden.find_child("widened_edge", true, false) as Node3D).hide()
	_drops = GardenFountain.globes(_garden)
	_belt.multimesh = _belt.multimesh.duplicate() as MultiMesh
	_belt.multimesh.instance_count = 24
	var dice := RandomNumberGenerator.new()
	dice.seed = 881389
	for i in _belt.multimesh.instance_count:
		var turn := dice.randf_range(0.0, TAU)
		var size := dice.randf_range(.4, 2.1)
		var rock := Basis.from_euler(Vector3(turn * .7, turn, turn * .3)).scaled(Vector3(1.3, .7, .85) * size)
		var origin := Vector3(dice.randf_range(-19.0, 19.0), dice.randf_range(-4.0, 1.8), dice.randf_range(-8.8, 4.0))
		_belt.multimesh.set_instance_transform(i, Transform3D(rock, origin))
		_belt.multimesh.set_instance_color(i, Color("#685365").lerp(Color("#bd9d91"), dice.randf()))


func visit(id: int, star: StarChart.Star, drilled: bool) -> void:
	_age = 0.0
	_sun.visible = star.kind in [StarChart.Kind.STAR, StarChart.Kind.PAIR]
	_companion.visible = star.kind == StarChart.Kind.PAIR
	_sun.scale = Vector3.ONE * (0.62 if id == StarChart.DIM else 1.21 if id == StarChart.BIG_BLUE else 0.96)
	_sun.position = Vector3(0, 0, -2.9)
	_belt.visible = star.kind == StarChart.Kind.BELT
	_garden.visible = star.kind == StarChart.Kind.GARDEN
	_cover.visible = not drilled
	_sunlight.set_shader_parameter("tint", star.tint)
	_camera.make_current()
	show()
	advance(0.0)


func advance(delta: float) -> void:
	_age += delta
	if _sun.visible:
		_sunlight.set_shader_parameter("age", _age)
	if _companion.visible:
		var orbit := Vector3(cos(_age * .21) * 5.2, 0.0, sin(_age * .21) * 3.0)
		var mid := Vector3(0, 0, -2.9)
		_sun.position = mid - orbit
		_companion.position = mid + orbit
		_companion_light.set_shader_parameter("age", _age)
	if _belt.visible:
		_belt.rotation.y = .014 * _age
	if _garden.visible:
		_garden.basis = Basis(_garden_axis, _age * TAU / 90.0).scaled(Vector3.ONE * .81)
		GardenFountain.advance(_drops, _age)
