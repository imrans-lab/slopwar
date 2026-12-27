extends MeshInstance3D

var _duration: float
var _paint := ShaderMaterial.new()


func _init(at: Vector2, tint: Color, impact: bool, warm := false) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * (2.2 if impact else 1.05)
	mesh = plane
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	position = Field.to_scene(at)
	_paint.shader = preload("res://src/effects/torpedo_flash.gdshader")
	_paint.set_shader_parameter("tint", tint)
	_paint.set_shader_parameter("progress", 1.0 if warm else 0.0)
	material_override = _paint
	_duration = 0.0 if warm else (0.24 if impact else 0.1)


func _ready() -> void:
	if _duration == 0.0:
		return
	var tween := create_tween()
	tween.tween_property(_paint, "shader_parameter/progress", 1.0, _duration).from(0.0)
	tween.tween_callback(queue_free)
