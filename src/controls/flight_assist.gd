class_name FlightAssist
extends RefCounted
## Flight decisions shared by computer pilots and co-pilots.

const LOOK := 1.0 / 15.0
const AIM_LOOKS := 60  ## Four seconds of torpedo flight.


static func transfer(ship: ShipState, goal: float, reserve: float, refill_below: float, previous: int) -> int:
	if ship.shield < refill_below and ship.shield < goal and ship.energy > reserve + 6.0:
		return 1
	if ship.energy < reserve and ship.shield > goal + 4.0:
		return -1
	if previous == 1 and (ship.shield > goal or ship.energy < reserve):
		return 0
	if previous == -1 and (ship.shield < goal or ship.energy > reserve + 6.0):
		return 0
	return previous


static func beam_path_clear(ship: ShipState, target: ShipState) -> bool:
	if not ship.field.has_hole():
		return true
	var nearest := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, ship.body.position, target.body.position)
	return nearest.length() > Field.HORIZON * 1.1


static func torpedo_would_hit(ship: ShipState, target: ShipState, nose: Vector2) -> bool:
	var shot := TorpedoState.launched_from(ship, nose)
	var prey := GravityWell.Body.new(target.body.position, target.body.velocity)
	for step in AIM_LOOKS:
		ship.field.move(shot, LOOK)
		if shot.clock > ship.profile.torpedo_life:
			break
		ship.field.move(prey, LOOK)
		if shot.position.distance_to(prey.position) < DuelRules.HIT_RADIUS:
			return true
		if ship.field.is_captured(shot.position):
			break
	return false
