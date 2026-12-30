class_name GravityWell
extends RefCounted
## Gravity and time dilation around one central body on the flat play field.
##
## Time runs at rate(r) = 1 - horizon / r: normal far away, stopped at the horizon.
## Everything with mass uses its own slowed time. Beams ignore it.
## This is stronger than a real hovering clock, sqrt(1 - horizon / r), so players can see it.

var horizon: float
var strength: float  ## G times mass.
var top_speed: float  ## Fastest anything may move on screen, gravity boosts included.


func _init(horizon_radius: float, gravity_strength: float, fastest: float) -> void:
	horizon = horizon_radius
	strength = gravity_strength
	top_speed = fastest


func rate(position: Vector2) -> float:
	if horizon == 0.0:
		return 1.0
	return maxf(0.0, 1.0 - horizon / maxf(position.length(), horizon))


func acceleration(position: Vector2) -> Vector2:
	if strength == 0.0:
		return Vector2.ZERO
	return -position * strength / pow(maxf(position.length(), horizon), 3.0)


## Speed at the far end of an ellipse whose nearest and farthest points are given.
func apoapsis_speed(nearest: float, farthest: float) -> float:
	return sqrt(strength * (2.0 / farthest - 2.0 / (nearest + farthest)))


## Moves a body through `delta` seconds of distant time.
func advance(body: Body, delta: float) -> void:
	if horizon == 0.0 and strength == 0.0:
		body.position += body.velocity * delta
		body.velocity = body.velocity.limit_length(top_speed)
		body.clock += delta
		return
	var own := delta * rate(body.position)
	body.velocity += acceleration(body.position) * own * 0.5
	body.position += body.velocity * own
	body.velocity += acceleration(body.position) * own * 0.5
	# Limiting on-screen speed leaves close orbits alone, because time is slow there.
	body.velocity = body.velocity.limit_length(top_speed / maxf(rate(body.position), 0.001))
	body.clock += own


class Body:
	extends RefCounted
	var position: Vector2
	var velocity: Vector2  ## Measured in the body's own time.
	var clock := 0.0  ## Seconds the body itself has lived through.

	func _init(start: Vector2, start_velocity: Vector2) -> void:
		position = start
		velocity = start_velocity
