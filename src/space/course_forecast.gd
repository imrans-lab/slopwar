class_name CourseForecast
extends RefCounted
## Predicts a coasting course without moving the ship.

enum Result { UNAVAILABLE, SAFE, CAPTURED }

const SECONDS := 3.0
const STEPS := 64

var points := PackedVector2Array()
var _coast := GravityWell.Body.new(Vector2.ZERO, Vector2.ZERO)


func follow(ship: ShipState, collect_points: bool) -> Result:
	_coast.position = ship.body.position
	_coast.velocity = ship.body.velocity
	_coast.clock = 0.0
	if collect_points:
		points.clear()
		points.append(_coast.position)
	for step in STEPS:
		ship.field.move(_coast, SECONDS / STEPS)
		if collect_points:
			points.append(_coast.position)
		if ship.field.is_captured(_coast.position):
			return Result.CAPTURED
	return Result.SAFE
