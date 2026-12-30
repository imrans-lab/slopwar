class_name Torpedo
extends MeshInstance3D
## A glowing head and its wake on one strip. Reset its history at a wrap.

const TRAIL := preload("res://src/effects/torpedo.gdshader")
const SPACING := 0.18
const SEED_SAMPLE_TIME := 1.0 / 60.0  ## A seed trail keeps under half a second of flight.
const SAMPLES := 26  ## Matches the path uniform in the shader.

static var _strip := _make_strip()

var tint: Color
var _state: TorpedoState
var _seed: bool
var _since_sample := 0.0
var _paint := ShaderMaterial.new()
var _path := PackedVector2Array()


func _init(state: TorpedoState, colour: Color) -> void:
	_state = state
	_seed = state.profile.kind == ShipProfile.Kind.MANTA
	tint = colour
	mesh = _strip
	extra_cull_margin = Field.SIZE.x * 0.5 + 1.0
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	_paint.shader = TRAIL
	_paint.set_shader_parameter("tint", tint)
	_paint.set_shader_parameter("seed", _seed)
	material_override = _paint
	_path.resize(SAMPLES)
	_path.fill(state.body.position)
	show_now()


func show_now(delta: float = 0.0) -> void:
	var body := _state.body
	var step := (body.position - _path[0]).abs()
	if step.x > Field.SIZE.x * 0.5 or step.y > Field.SIZE.y * 0.5:
		_path.fill(body.position)
		_since_sample = 0.0
	elif _seed:
		_since_sample += delta
		if _since_sample >= SEED_SAMPLE_TIME - 0.000001:
			_since_sample = maxf(0.0, _since_sample - SEED_SAMPLE_TIME)
			_path.insert(1, _path[0])
			_path.resize(SAMPLES)
	elif body.position.distance_to(_path[1]) >= SPACING:
		_path.insert(1, _path[1].move_toward(body.position, SPACING))
		_path.resize(SAMPLES)
	_path[0] = body.position
	var look := Vector2(_state.field.reddening(body.position), 0.0) if _state.falling < 0.0 \
		else Field.fall_colour(_state.falling / Field.FALL_TIME)
	_paint.set_shader_parameter("path", _path)
	_paint.set_shader_parameter("flight", Vector4(body.velocity.angle(), body.clock, look.x, look.y))


static func _make_strip() -> PlaneMesh:
	var strip := PlaneMesh.new()
	strip.subdivide_depth = SAMPLES - 1
	return strip
