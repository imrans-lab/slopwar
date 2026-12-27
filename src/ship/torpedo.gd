class_name Torpedo
extends Node3D
## Shows the torpedo as it flies and falls.

const MODEL := preload("res://assets/generated/torpedo.glb")
const THICKNESS := Vector3(0.2, 0.2, 0.12)  ## Thicker than life, so it reads from above.

var _state: TorpedoState
var _model: Node3D = MODEL.instantiate()
var _skins: Array[ShaderMaterial] = []


func _init(state: TorpedoState) -> void:
	_state = state
	_skins = HullSkin.dress(_model)
	add_child(_model)


func show_now() -> void:
	var body := _state.body
	var part := maxf(0.0, _state.falling / Field.FALL_TIME)
	var look := Vector2(_state.field.reddening(body.position), 0.0) if _state.falling < 0.0 else Field.fall_colour(part)
	_model.position = Field.to_scene(body.position)
	_model.basis = Field.tide(body.position, part) * Basis.looking_at(Field.to_scene(body.velocity)) \
		* Basis.from_scale(THICKNESS)
	HullSkin.redshift(_skins, look.x, look.y)
