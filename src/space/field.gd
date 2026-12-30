class_name Field
extends RefCounted
## The flat play field: its size, its black hole, and how it maps to the 3D scene.

enum Map { BLACK_HOLE, DEEP_SPACE }

const MAP_NAMES: Array[String] = ["Black hole", "Deep space"]
const HEIGHT := 20.8
const SIZE := Vector2(37.0, HEIGHT)  ## Leaving one edge brings you back at the opposite one.
const HORIZON := 2.6
const GRAVITY := 143.0
const CROSSING_TIME := 5.0  ## Seconds to cross the screen at top speed.
const CAPTURE_RATE := 0.06  ## Time this slow means the horizon has you.
const REDDEN_FROM := 0.5  ## Things start to look red when their time runs this slow.
const FALL_TIME := 3.6  ## How long a captured thing takes to redden and fade.

var map: Map
var well: GravityWell


func _init(layout: Map = Map.BLACK_HOLE) -> void:
	map = layout
	var radius := HORIZON if has_hole() else 0.0
	var strength := GRAVITY if has_hole() else 0.0
	well = GravityWell.new(radius, strength, SIZE.x / CROSSING_TIME)


func has_hole() -> bool:
	return map == Map.BLACK_HOLE


func move(body: GravityWell.Body, delta: float) -> void:
	well.advance(body, delta)
	body.position = (body.position + SIZE / 2.0).posmodv(SIZE) - SIZE / 2.0


func is_captured(at: Vector2) -> bool:
	return well.rate(at) < CAPTURE_RATE


static func to_scene(point: Vector2) -> Vector3:
	return Vector3(point.x, 0.0, point.y)


## Light climbing out of the well loses energy, so things redden as their time slows.
func reddening(at: Vector2) -> float:
	return 0.75 * (1.0 - smoothstep(CAPTURE_RATE, REDDEN_FROM, well.rate(at)))


## Redness (x) and fading (y) of something `part` (0 to 1) of the way through its fall.
static func fall_colour(part: float) -> Vector2:
	return Vector2(0.75 + 0.25 * smoothstep(0.0, 0.3, part), smoothstep(0.3, 1.0, part))


## Stretches a falling thing toward the hole and squeezes it sideways.
static func tide(at: Vector2, part: float) -> Basis:
	var pull := smoothstep(0.0, 0.9, part)
	var down := to_scene(at).normalized()
	var frame := Basis(down, Vector3.UP, down.cross(Vector3.UP))
	return frame * Basis.from_scale(Vector3(1.0 + 0.8 * pull, 1.0 - 0.5 * pull, 1.0 - 0.5 * pull)) * frame.inverse()
