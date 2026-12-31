class_name Ship
extends Node3D
## Shows the ship and its effects.

const SCALE := 0.2
const VINE := preload("res://src/effects/vine.gdshader")
const GLOW := preload("res://src/effects/manta_glow.gdshader")
const MANTA_GREEN := Color(0.44, 0.97, 0.27)
const MANTA_PINK := Color(1.0, 0.26, 0.65)

const MODELS: Array[PackedScene] = [
	preload("res://assets/generated/ship_a.glb"),
	preload("res://assets/generated/ship_b.glb"),
	preload("res://assets/generated/ship_c.glb"),
]
const PODS: Array[PackedScene] = [
	preload("res://assets/generated/escape_pod.glb"),
	preload("res://assets/generated/giraffe_pod.glb"),
	preload("res://assets/generated/plant_pod.glb"),
]

@export var kind := ShipProfile.Kind.LANCE
@export var letter := "a"  ## Picks this ship's own alarm and explosion sounds.
@export var strobe_colour := Color.WHITE
@export var debris_colour := Color.GRAY
@export var glow_colour := Color.WHITE

var second_manta := false
var state: ShipState
var _flames: Node3D
var _fallen := 0.0
var _core: ShaderMaterial
var _core_glow := 0.0
var _vine: ShaderMaterial
var _halo: MeshInstance3D
var _wash: MeshInstance3D

@onready var _hull: Node3D = $Hull
@onready var _strobe: OmniLight3D = $Hull/Strobe
@onready var _beam: MeshInstance3D = $Beam
@onready var _bubble: MeshInstance3D = $Bubble
@onready var _jump: HyperspaceJump = $HyperspaceJump


func _ready() -> void:
	state = ShipState.new(letter, kind)
	var look := MODELS[kind].instantiate() as Node3D
	_hull.add_child(look)
	_flames = look.find_child("drive", true, false)
	_jump.setup(look)
	if kind == ShipProfile.Kind.MANTA:
		var core := look.find_child("core", true, false) as MeshInstance3D
		_core = core.material_override as ShaderMaterial
		_core_glow = _core.get_shader_parameter("glow_energy")
		glow_colour = MANTA_PINK if second_manta else MANTA_GREEN
		strobe_colour = glow_colour.lightened(.36)
		debris_colour = Color(.27, .12, .32) if second_manta else Color(.12, .38, .18)
		if second_manta:
			tint_violet_manta(look)
		_vine = dress_vine(_beam, glow_colour)
		_halo = make_glow(glow_colour, Vector2(3.9, 6.7), .47)
		_halo.position = Vector3(0.0, 1.34, -1.78)
		_hull.add_child(_halo)
		_wash = make_glow(glow_colour, Vector2(9.4, 4.4))
		_wash.position = Vector3(0.0, .035, 2.8)
		_hull.add_child(_wash)
	_strobe.light_color = strobe_colour
	visible = false


func show_now(target: ShipState, delta: float) -> void:
	_beam.visible = state.beam_active()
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
	var shift := state.field.reddening(state.body.position)
	_jump.redshift(shift, 0.0)
	_jump.show_at(_hull, at, ahead, state.jump)
	_flames.visible = state.thrusting or state.jump.engines_lit()
	if _core != null:
		var charge := state.energy / ShipState.FULL_POOL
		_core.set_shader_parameter("glow_energy", _core_glow * charge)
		var halo_size := lerpf(.82, 1.06, charge)
		_halo.scale = Vector3(halo_size, 1.0, halo_size)
		_halo.visible = not state.jump.is_cut()
		_wash.visible = _flames.visible and not state.jump.is_cut()
		(_halo.material_override as ShaderMaterial).set_shader_parameter("intensity", .85 * charge * (1.0 - shift))
		(_wash.material_override as ShaderMaterial).set_shader_parameter("intensity", .55 * (1.0 - shift))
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
		if _vine != null:
			_vine.set_shader_parameter("reach", reach)
			_vine.set_shader_parameter("age", state.body.clock)
			_vine.set_shader_parameter("pulse", clampf(state.beam_left / state.profile.beam_reload, 0.0, 1.0))


static func dress_vine(view: MeshInstance3D, tint: Color) -> ShaderMaterial:
	var strip := PlaneMesh.new()
	strip.size = Vector2(.72, 1.0)
	view.mesh = strip
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint := ShaderMaterial.new()
	paint.shader = VINE
	paint.set_shader_parameter("tint", tint)
	view.material_override = paint
	return paint


static func make_glow(tint: Color, size: Vector2, inner: float = 0.0) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = size
	var paint := ShaderMaterial.new()
	paint.shader = GLOW
	paint.set_shader_parameter("tint", tint)
	paint.set_shader_parameter("inner", inner)
	var view := MeshInstance3D.new()
	view.mesh = plane
	view.material_override = paint
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return view


static func tint_violet_manta(look: Node3D) -> void:
	for part: MeshInstance3D in look.find_children("*", "MeshInstance3D", true, false):
		var paint := part.material_override as ShaderMaterial
		var colour: Color = paint.get_shader_parameter("colour")
		var glow: Color = paint.get_shader_parameter("glow")
		var bright := part.name == "core" or part.name.begins_with("drive")
		paint.set_shader_parameter("colour", violet_manta_colour(colour, bright))
		paint.set_shader_parameter("glow", violet_manta_colour(glow, bright))


static func violet_manta_colour(colour: Color, bright: bool) -> Color:
	return Color.from_hsv(.90 if bright else .77, colour.s, colour.v)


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
	if _halo != null:
		_halo.hide()
		_wash.hide()
	var look := Field.fall_colour(part)
	_jump.redshift(look.x, look.y)
