class_name HyperspaceJump
extends Node3D
## Shows the two hyperspace windows and the cut across the hull.

const REACH := 1.75  ## Window travel ahead of and behind the ship's middle.
const TILT := deg_to_rad(48.0)  ## Leans the window toward the camera overhead.
const SIZE := 4.4
const SNAP := 0.16
const RIPPLE := 0.9

var _hull: Array[ShaderMaterial] = []
var _window := MeshInstance3D.new()
var _glass := ShaderMaterial.new()
var _ring := MeshInstance3D.new()
var _wave := ShaderMaterial.new()
var _light := OmniLight3D.new()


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


## Draws the current moment for a ship at `at` whose nose points along `ahead`.
func show_at(model: Node3D, at: Vector3, ahead: Vector3, jump: ShipState.JumpState) -> void:
	var arriving := jump.phase == ShipState.JumpState.Phase.EXIT_OPEN or jump.phase == ShipState.JumpState.Phase.EMERGE
	var sweeping := jump.phase == ShipState.JumpState.Phase.ENTER or jump.phase == ShipState.JumpState.Phase.EMERGE
	var part := jump.age / maxf(ShipState.JumpState.LASTS[jump.phase], 0.001)
	var slide := smoothstep(0.0, 1.0, part) if sweeping else 0.0
	model.visible = jump.phase != ShipState.JumpState.Phase.AWAY and jump.phase != ShipState.JumpState.Phase.EXIT_OPEN

	# Lean the top away from the visible half of the ship, so the window never covers it.
	var lean := -ahead if arriving else ahead
	var normal := (ahead * cos(TILT) + (Vector3.UP if arriving else Vector3.DOWN) * sin(TILT)).normalized()
	var place := at + ahead * lerpf(REACH, -REACH, slide)
	for skin in _hull:
		skin.set_shader_parameter("cut_point", place)
		skin.set_shader_parameter("cut_normal", (-normal if arriving else normal) if sweeping else Vector3.ZERO)

	var size := 0.0
	if jump.phase == ShipState.JumpState.Phase.OPEN or jump.phase == ShipState.JumpState.Phase.EXIT_OPEN:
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
