class_name GalaxyBackdrop
extends Sprite2D
## One fixed telescope image and one draw for the pinpoints above it.

const STARS := 5200
const CENTRE := Vector2(960, 540)
const NEIGHBOURHOOD := Vector2(-402, 115)

@onready var _points: MultiMeshInstance2D = $Stars


func _ready() -> void:
	var point := QuadMesh.new()
	point.size = Vector2(2, 2)
	var stars := MultiMesh.new()
	stars.transform_format = MultiMesh.TRANSFORM_2D
	stars.use_colors = true
	stars.mesh = point
	stars.instance_count = STARS
	_points.multimesh = stars
	var dice := RandomNumberGenerator.new()
	dice.seed = 298681
	for i in STARS:
		var at := Vector2(dice.randf_range(-960.0, 960.0), dice.randf_range(-540.0, 540.0))
		var light := Color("#86aee7").lerp(Color("#ffe1ba"), dice.randf())
		var brightness := pow(dice.randf(), 5.0)
		var size := .36 + 1.16 * brightness
		light.a = .07 + .52 * brightness
		stars.set_instance_transform_2d(i, Transform2D(0.0, Vector2.ONE * size, 0.0, at))
		stars.set_instance_color(i, light)


func frame(zoom: float, clock: float) -> void:
	var magnification := lerpf(1.24, 3.2, zoom)
	rotation = sin(clock * .021) * .023
	scale = Vector2.ONE * magnification
	position = CENTRE - NEIGHBOURHOOD.rotated(rotation) * (zoom * magnification)
	var exposure := lerpf(.91, .27, zoom)
	self_modulate = Color(exposure, exposure, exposure, 1.0)
	_points.modulate.a = lerpf(.58, 1.0, zoom)


func neighbourhood() -> Vector2:
	return to_global(NEIGHBOURHOOD)
