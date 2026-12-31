class_name StoryJourney
extends Node3D
## An eight-second flight viewed from outside the formation.

const SECONDS := 8.0
const RAMP := 3.4
const TURN_END := SECONDS - RAMP
const TOP := .91
const RAMP_MONTHS := 17.8

var _age := 0.0
var _distance := 0.0

@onready var _formation: Node3D = $Formation
@onready var _fleet: StoryFleet = $Formation/Fleet
@onready var _sky: ShaderMaterial = ($Sky as MeshInstance3D).get_active_material(0) as ShaderMaterial
@onready var _camera: Camera3D = $Camera
@onready var _view_height := _camera.position.y
@onready var _exhaust: MeshInstance3D = $Formation/Fleet/Exhaust
@onready var _drive: ShaderMaterial = _exhaust.get_active_material(0) as ShaderMaterial


func _ready() -> void:
	_fleet.add_escort_plumes(_exhaust.mesh)


func begin(lances: int, origin: StarChart.Star, destination: StarChart.Star) -> void:
	_age = 0.0
	_distance = 0.0
	_fleet.form(lances)
	_sky.set_shader_parameter("departure_kind", origin.kind)
	_sky.set_shader_parameter("arrival_kind", destination.kind)
	_sky.set_shader_parameter("departure_tint", origin.tint)
	_sky.set_shader_parameter("arrival_tint", destination.tint)
	_camera.make_current()
	show()
	_pose()


func advance(delta: float) -> bool:
	_age = minf(_age + delta, SECONDS)
	_distance += speed() * delta * 11.0
	_pose()
	return _age == SECONDS


func speed() -> float:
	# Linear rapidity represents constant proper acceleration as the fleet feels it.
	return tanh(atanh(TOP) * minf(1.0, minf(_age, SECONDS - _age) / RAMP))


func turning() -> bool:
	return _age >= RAMP and _age < TURN_END


func show_turn_caption() -> bool:
	return _age >= RAMP and _age < 7.3


static func months_at(seconds: float) -> float:
	var ramps := minf(seconds, RAMP) + maxf(0.0, seconds - TURN_END)
	return ramps * RAMP_MONTHS / RAMP


func _pose() -> void:
	var beta := speed()
	var turn := smoothstep(RAMP, TURN_END, _age)
	_fleet.rotation.y = PI * turn
	_camera.position.y = _view_height + 4.0 * sin(PI * turn)
	_formation.scale.x = sqrt(1.0 - beta * beta)
	_formation.position.x = lerpf(-2.4, 2.2, _age / SECONDS)
	var thrust := smoothstep(0.0, .38, _age) * (1.0 - smoothstep(7.12, 7.80, _age))
	var burning := not turning() and thrust > 0.0
	_drive.set_shader_parameter("thrust", thrust)
	_fleet.show_drives(burning)
	_exhaust.visible = burning
	_sky.set_shader_parameter("beta", beta)
	_sky.set_shader_parameter("flight", _age / SECONDS)
	_sky.set_shader_parameter("distance_travelled", _distance)
