class_name TorpedoState
extends RefCounted
## A projectile in its own time, with limited steering on some hulls.

const ARMING_TIME := 0.5  ## Until then it cannot hit the ship that fired it.
const HOMING_CONE := deg_to_rad(30.0)

var body: GravityWell.Body
var fired_by: ShipState
var profile: ShipProfile
var field: Field
var falling := -1.0  ## Seconds since the horizon caught it, or -1.


func _init(space: Field, firing: ShipState) -> void:
	field = space
	fired_by = firing
	profile = firing.profile
	body = launched_from(firing, firing.nose())


## Where a torpedo fired along `nose` starts, and how fast.
static func launched_from(firing: ShipState, nose: Vector2) -> GravityWell.Body:
	var start := firing.body
	return GravityWell.Body.new(start.position + nose * ShipState.NOSE,
		nose * (firing.profile.torpedo_speed + maxf(0.0, start.velocity.dot(nose))))


## Use the same separation as hits, with the two positions already wrapped by Field.
func steer_toward(target: ShipState, delta: float) -> void:
	if falling >= 0.0 or not target.is_here():
		return
	var gap := target.body.position - body.position
	if gap.is_zero_approx() or body.velocity.is_zero_approx():
		return
	var angle := body.velocity.angle_to(gap)
	if absf(angle) <= HOMING_CONE:
		var turn := profile.torpedo_turn * field.well.rate(body.position) * delta
		turn = minf(turn, profile.torpedo_turn * maxf(0.0, profile.torpedo_life - body.clock))
		body.velocity = body.velocity.rotated(clampf(angle, -turn, turn))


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
	return body.clock > profile.torpedo_life or falling > Field.FALL_TIME
