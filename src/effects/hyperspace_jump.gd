class_name HyperspaceJump
extends Node3D
## Shows the two hyperspace windows and the cut across the hull.

const REACH := 1.75  ## Window travel ahead of and behind the ship's middle.
const TILT := deg_to_rad(48.0)  ## Leans the window toward the camera overhead.
const SNAP := 0.16
const RIPPLE := 0.9
const Phase := ShipState.JumpState.Phase

var _hull: Array[ShaderMaterial] = []

@onready var _window: MeshInstance3D = $Window
@onready var _ring: MeshInstance3D = $Ring
@onready var _light: OmniLight3D = $Light
@onready var _glass: ShaderMaterial = _window.get_active_material(0) as ShaderMaterial
@onready var _wave: ShaderMaterial = _ring.get_active_material(0) as ShaderMaterial


func setup(model: Node3D) -> void:
	_hull = HullSkin.dress(model)


## Reddens and fades the hull near the event horizon.
func redshift(shift: float, fade: float) -> void:
	HullSkin.redshift(_hull, shift, fade)


## Draws the current moment for a ship at `at` whose nose points along `ahead`.
func show_at(model: Node3D, at: Vector3, ahead: Vector3, jump: ShipState.JumpState) -> void:
	var arriving := jump.phase == Phase.EXIT_OPEN or jump.phase == Phase.EMERGE
	var sweeping := jump.phase == Phase.ENTER or jump.phase == Phase.EMERGE
	var part := jump.age / maxf(ShipState.JumpState.LASTS[jump.phase], 0.001)
	var slide := smoothstep(0.0, 1.0, part) if sweeping else 0.0
	model.visible = jump.phase != Phase.AWAY and jump.phase != Phase.EXIT_OPEN

	# Lean the top away from the visible half of the ship, so the window never covers it.
	var lean := -ahead if arriving else ahead
	var normal := (ahead * cos(TILT) + (Vector3.UP if arriving else Vector3.DOWN) * sin(TILT)).normalized()
	var place := at + ahead * lerpf(REACH, -REACH, slide)
	for skin in _hull:
		skin.set_shader_parameter("cut_point", place)
		skin.set_shader_parameter("cut_normal", (-normal if arriving else normal) if sweeping else Vector3.ZERO)

	var size := 0.0
	if jump.phase == Phase.OPEN or jump.phase == Phase.EXIT_OPEN:
		size = ease(part, 0.35)
	elif sweeping:
		size = 1.0
	if size > 0.0:
		_window.position = place
		_window.basis = Basis.looking_at(normal, lean)
		_ring.position = place
	else:  # Snap shut where it last was.
		size = clampf(1.0 - (jump.time - jump.shut_at) / SNAP, 0.0, 1.0)
	_window.visible = size > 0.0
	_glass.set_shader_parameter("open", size)
	_glass.set_shader_parameter("time", jump.time)
	_light.visible = _window.visible
	_light.position = _window.position + Vector3.UP * 0.8
	_light.light_energy = 5.0 * size
	var wave := (jump.time - jump.shut_at) / RIPPLE
	_ring.visible = wave >= 0.0 and wave < 1.0
	_wave.set_shader_parameter("age", wave)
