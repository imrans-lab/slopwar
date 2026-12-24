class_name MissileState
extends RefCounted
## An unguided missile. Gravity bends its path and slows its time.

const SPEED := 5.0  ## Faster than the ship that fired it.
const LIFE := 9.0  ## In the missile's own seconds, like the next one.
const ARMING_TIME := 0.5  ## Until then it cannot hit the ship that fired it.
const DAMAGE := 4.0

var body: GravityWell.Body
var fired_by: ShipState
var field: Field
var falling := -1.0  ## Seconds since the horizon caught it, or -1.


func _init(space: Field, firing: ShipState) -> void:
	field = space
	fired_by = firing
	body = launched_from(firing, firing.nose())


## Where a missile fired along `nose` starts, and how fast.
static func launched_from(firing: ShipState, nose: Vector2) -> GravityWell.Body:
	var start := firing.body
	return GravityWell.Body.new(start.position + nose * ShipState.NOSE,
		nose * (SPEED + maxf(0.0, start.velocity.dot(nose))))


func can_hit(ship: ShipState) -> bool:
	return falling < 0.0 and (ship != fired_by or body.clock > ARMING_TIME)


## Returns true at the moment the horizon catches it.
func advance(delta: float) -> bool:
	if falling >= 0.0:
		falling += delta
	elif field.is_captured(body.position):
		falling = 0.0
		return true
	return false


func is_spent() -> bool:
	return body.clock > LIFE or falling > Field.FALL_TIME
