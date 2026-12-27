class_name CourseLine
extends Node2D
## Draws the forecast in the same viewport as the ship.

const DANGER := Color(1.0, 0.24, 0.21)
const WIDTH := 2.0

var _segments := PackedVector2Array()
var _colour := Color.WHITE


func show_course(camera: Camera3D, points: PackedVector2Array, tint: Color, will_fall: bool) -> void:
	_colour = DANGER if will_fall else tint
	_segments.clear()
	for i in range(1, points.size()):
		var start := points[i - 1]
		var end := points[i]
		var gap := end - start
		var offset := Vector2(_wrap_offset(gap.x, Field.SIZE.x), _wrap_offset(gap.y, Field.SIZE.y))
		_segment(camera, start, end - offset)
		# Translate the short segment to the other edge rather than connecting the wrapped samples.
		if offset != Vector2.ZERO:
			_segment(camera, start + offset, end)
			if offset.x != 0.0 and offset.y != 0.0:
				var x_wrap := Vector2(offset.x, 0.0)
				var y_wrap := Vector2(0.0, offset.y)
				_segment(camera, start + x_wrap, end - y_wrap)
				_segment(camera, start + y_wrap, end - x_wrap)
	show()
	queue_redraw()


func _draw() -> void:
	if not _segments.is_empty():
		draw_multiline(_segments, _colour, WIDTH, true)


func _segment(camera: Camera3D, start: Vector2, end: Vector2) -> void:
	_segments.append(camera.unproject_position(Field.to_scene(start)))
	_segments.append(camera.unproject_position(Field.to_scene(end)))


static func _wrap_offset(gap: float, width: float) -> float:
	return signf(gap) * width if absf(gap) > 0.5 * width else 0.0
