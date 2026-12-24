class_name HyperspaceJump
extends Node3D
## One ship's hyperspace drive: the timing of a jump, its two windows, and the cut across the hull.
##
## A window opens at the nose and sweeps back over the ship, which vanishes as it passes.
## Later a window opens at the exit, a beat before the ship, and the ship emerges nose first.
## The ship can still be hit until half of it is gone.
## The drive works outside normal space, so slowed time near the hole does not slow it.

enum Phase { IDLE, OPEN, ENTER, AWAY, EXIT_OPEN, EMERGE, CLOSE }

const LASTS: Array[float] = [0.0, 0.14, 0.24, 0.9, 0.45, 0.35, 0.0]
const REACH := 1.75  ## Window travel ahead of and behind the ship's middle.
const TILT := deg_to_rad(48.0)  ## Leans the window toward the camera overhead.
const SIZE := 4.4
const SNAP := 0.16
const RIPPLE := 0.9

var phase := Phase.IDLE
var _age := 0.0
var _time := 0.0
var _hull: Array[ShaderMaterial] = []
var _window := MeshInstance3D.new()
var _glass := ShaderMaterial.new()
var _ring := MeshInstance3D.new()
var _wave := ShaderMaterial.new()
var _light := OmniLight3D.new()
var _shut_at := -INF


func setup(model: Node3D) -> void:
	_hull = HullSkin.dress(model)
	_glass.shader = preload("res://src/effects/window.gdshader")
	_wave.shader = preload("res://src/effects/ripple.gdshader")
	_window.mesh = _quad(SIZE, _glass)
	_ring.mesh = _quad(9.0, _wave)
	_ring.rotation.x = -PI / 2.0
	_light.light_color = Color(0.7, 0.4, 1.0)
	_light.omni_range = 9.0
	for node: Node3D in [_window, _ring, _light]:
		node.visible = false
		add_child(node)


func _quad(size: float, paint: ShaderMaterial) -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = paint
	return quad


## Reddens and fades the hull near the event horizon.
func redshift(shift: float, fade: float) -> void:
	HullSkin.redshift(_hull, shift, fade)


func start() -> void:
	if phase == Phase.IDLE:
		_enter(Phase.OPEN)


func _enter(next: Phase) -> void:
	phase = next
	_age = 0.0


## Moves the jump along. Returns true at the moment the ship must be moved to its exit.
func advance(delta: float) -> bool:
	_time += delta
	if phase == Phase.IDLE:
		return false
	_age += delta
	if _age < LASTS[phase]:
		return false
	if phase == Phase.ENTER or phase == Phase.EMERGE:
		_shut_at = _time
	_enter(Phase.IDLE if phase == Phase.EMERGE else (phase + 1) as Phase)
	return phase == Phase.EXIT_OPEN


## True while the ship is out of normal space, so nothing moves it.
func is_away() -> bool:
	return phase == Phase.AWAY


## True while too little of the ship is here to hit.
func is_untouchable() -> bool:
	return phase == Phase.AWAY or phase == Phase.EXIT_OPEN \
		or (phase == Phase.ENTER and _age > LASTS[phase] * 0.5) \
		or (phase == Phase.EMERGE and _age < LASTS[phase] * 0.5)


func is_busy() -> bool:
	return phase != Phase.IDLE


## True while a window is slicing the ship.
func is_cut() -> bool:
	return phase == Phase.ENTER or phase == Phase.EMERGE


func engines_lit() -> bool:
	return phase == Phase.OPEN or phase == Phase.ENTER or phase == Phase.EMERGE


## Draws the current moment for a ship at `at` whose nose points along `ahead`.
func show_at(model: Node3D, at: Vector3, ahead: Vector3) -> void:
	var arriving := phase == Phase.EXIT_OPEN or phase == Phase.EMERGE
	var sweeping := phase == Phase.ENTER or phase == Phase.EMERGE
	var part := _age / maxf(LASTS[phase], 0.001)
	var slide := smoothstep(0.0, 1.0, part) if sweeping else 0.0
	model.visible = phase != Phase.AWAY and phase != Phase.EXIT_OPEN

	# Lean the top away from the visible half of the ship, so the window never covers it.
	var lean := -ahead if arriving else ahead
	var normal := (ahead * cos(TILT) + (Vector3.UP if arriving else Vector3.DOWN) * sin(TILT)).normalized()
	var place := at + ahead * lerpf(REACH, -REACH, slide)
	for skin in _hull:
		skin.set_shader_parameter("cut_point", place)
		skin.set_shader_parameter("cut_normal", (-normal if arriving else normal) if sweeping else Vector3.ZERO)

	var size := 0.0
	if phase == Phase.OPEN or phase == Phase.EXIT_OPEN:
		size = ease(part, 0.35)
	elif sweeping:
		size = 1.0
	if size > 0.0:
		_window.position = place
		_window.basis = Basis.looking_at(normal, lean)
		_ring.position = place
	else:  # Snap shut where it last was.
		size = clampf(1.0 - (_time - _shut_at) / SNAP, 0.0, 1.0)
	_window.visible = size > 0.0
	_glass.set_shader_parameter("open", size)
	_glass.set_shader_parameter("time", _time)
	_light.visible = _window.visible
	_light.position = _window.position + Vector3.UP * 0.8
	_light.light_energy = 5.0 * size
	var wave := (_time - _shut_at) / RIPPLE
	_ring.visible = wave >= 0.0 and wave < 1.0
	_wave.set_shader_parameter("age", wave)
