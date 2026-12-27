class_name Torpedo
extends MeshInstance3D
## A small standing-in light while the final trail is chosen.

static var _dot := _make_dot()

var _state: TorpedoState
var _tint: Color
var _surface := StandardMaterial3D.new()


func _init(state: TorpedoState, tint: Color) -> void:
	_state = state
	_tint = tint
	mesh = _dot
	_surface.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_surface.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_surface.emission_enabled = true
	material_override = _surface
	show_now()


func show_now() -> void:
	var at := _state.body.position
	position = Field.to_scene(at)
	var look := Vector2(_state.field.reddening(at), 0.0) if _state.falling < 0.0 \
		else Field.fall_colour(_state.falling / Field.FALL_TIME)
	var tint := _tint.lerp(Color(1.0, 0.13, 0.02), look.x)
	_surface.albedo_color = Color(tint, 1.0 - look.y)
	_surface.emission = tint


static func _make_dot() -> SphereMesh:
	var dot := SphereMesh.new()
	dot.radius = 0.13
	dot.height = 0.26
	dot.radial_segments = 8
	dot.rings = 4
	return dot
