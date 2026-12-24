class_name Ship
extends Node3D
## Shows the ship and its effects.

const SCALE := 0.2

@export var model: PackedScene
@export var letter := "a"  ## Picks this ship's own alarm and explosion sounds.
@export var strobe_colour := Color.WHITE
@export var debris_colour := Color.GRAY
@export var glow_colour := Color.WHITE

var state: ShipState
var _flames: Node3D
var _fallen := 0.0

@onready var _hull: Node3D = $Hull
@onready var _strobe: OmniLight3D = $Hull/Strobe
@onready var _beam: MeshInstance3D = $Beam
@onready var _bubble: MeshInstance3D = $Bubble
@onready var _jump: HyperspaceJump = $HyperspaceJump


func _ready() -> void:
	state = ShipState.new(letter)
	var look := model.instantiate() as Node3D
	_hull.add_child(look)
	_flames = look.find_child("drive", true, false)
	_strobe.light_color = strobe_colour
	_jump.setup(look)
	visible = false


func show_now(target: ShipState, delta: float) -> void:
	_beam.visible = state.beam_left > 0.0 and not state.is_dead
	_bubble.visible = state.bubble_left > 0.0 and state.is_here()
	if state.is_falling:
		_show_fall(delta)
		return
	_hull.visible = not state.is_dead
	_jump.visible = not state.is_dead
	if state.is_dead:
		return
	var at := Field.to_scene(state.body.position)
	var ahead := Field.to_scene(state.nose())
	_hull.position = at
	_hull.basis = Basis.looking_at(ahead).scaled(Vector3.ONE * SCALE)
	_jump.redshift(state.field.reddening(state.body.position), 0.0)
	_jump.show_at(_hull, at, ahead, state.jump)
	_flames.visible = state.thrusting or state.jump.engines_lit()
	_strobe.visible = fmod(state.body.clock, 1.0) < 0.16 and not state.jump.is_cut()
	_bubble.position = at
	(_bubble.material_override as ShaderMaterial).set_shader_parameter("strength", 1.6 * state.bubble_left / ShipState.BUBBLE_TIME)
	if _beam.visible:  # Fixed to the nose, so it swings and drifts with the ship.
		var start := state.body.position + state.nose() * ShipState.NOSE
		var reach := 0.0 if state.beam_starts_inside_horizon(start) else state.beam_reach(start, target)
		if reach <= 0.0:
			_beam.visible = false
			return
		_beam.position = at + ahead * (ShipState.NOSE + reach / 2.0)
		_beam.basis = Basis.looking_at(ahead) * Basis.from_scale(Vector3(1.0, 1.0, maxf(reach, 0.01)))


## A captured ship seen from far away: it hangs at the horizon, stretches, reddens and goes dark.
func _show_fall(delta: float) -> void:
	_fallen += delta
	var part := _fallen / Field.FALL_TIME
	_hull.visible = part < 1.0
	_hull.position = Field.to_scene(state.body.position)
	_hull.basis = Field.tide(state.body.position, part) \
		* Basis.looking_at(Field.to_scene(state.nose())).scaled(Vector3.ONE * SCALE)
	_strobe.visible = false
	_flames.visible = false
	var look := Field.fall_colour(part)
	_jump.redshift(look.x, look.y)
