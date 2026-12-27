class_name WarningVoices
extends RefCounted
## Observes flight state to queue advice. The forecast moves its own body.

enum Line { JUMP, SHIELDS, ENERGY }

const LABELS: Array[String] = ["jump", "shields", "energy"]
const SHIELD_REARM := 20.0
const ENERGY_LOW := 12.0
const ENERGY_REARM := 16.0
const SAFE_SECONDS := 2.0
const MAX_WAIT := 1.5
const FORECAST_SECONDS := 3.0
const FORECAST_STEPS := 64
const NONE := -1

class Seat:
	var armed: Array[bool] = [true, true, true]
	var waiting: Array[float] = [-1.0, -1.0, -1.0]
	var safe_seconds := 0.0
	var is_robot := false

var _seats: Array[Seat] = [Seat.new(), Seat.new()]
var _coast := GravityWell.Body.new(Vector2.ZERO, Vector2.ZERO)


func clear_pending() -> void:
	for seat in _seats:
		seat.waiting.fill(-1.0)


func rearm_jump(index: int) -> void:
	_seats[index].armed[Line.JUMP] = true
	_seats[index].waiting[Line.JUMP] = -1.0


func observe(ships: Array[ShipState], pilots: Array[Pilot], delta: float, enabled: bool) -> void:
	for i in ships.size():
		var seat := _seats[i]
		var ship := ships[i]
		if pilots[i] == null or ship.is_dead:
			seat.waiting.fill(-1.0)
			continue
		seat.is_robot = pilots[i] is ComputerPilot
		var can_coast := not seat.is_robot and not ship.jump.is_busy()
		var will_fall := can_coast and _will_fall(ship)
		seat.safe_seconds = seat.safe_seconds + delta if can_coast and not will_fall else 0.0
		_update(seat, Line.JUMP, will_fall and ship.energy >= ShipState.JUMP_COST, seat.safe_seconds >= SAFE_SECONDS,
			delta, enabled)
		_update(seat, Line.SHIELDS, ship.shield < ShipState.LOW_SHIELD, ship.shield >= SHIELD_REARM, delta, enabled)
		_update(seat, Line.ENERGY, ship.energy < ENERGY_LOW, ship.energy >= ENERGY_REARM, delta, enabled)


func _update(seat: Seat, line: Line, needed: bool, recovered: bool, delta: float, enabled: bool) -> void:
	if recovered:
		seat.armed[line] = true
	if needed and seat.armed[line]:
		seat.armed[line] = false
		seat.waiting[line] = 0.0 if enabled else -1.0
	elif seat.waiting[line] >= 0.0:
		seat.waiting[line] += delta
		if not needed or not enabled or seat.waiting[line] > MAX_WAIT:
			seat.waiting[line] = -1.0


## Human warnings go first and may interrupt a robot. Only a jump warning can interrupt a person.
func take(alarm_finished: Array[bool], speaking: int, speaking_for_robot: bool) -> int:
	var human_lines := LABELS.size()
	if speaking != NONE and not speaking_for_robot:
		human_lines = 0 if speaking % LABELS.size() == Line.JUMP else 1
	for for_robot: bool in [false, true]:
		if for_robot and speaking != NONE:
			return NONE
		var lines := LABELS.size() if for_robot else human_lines
		for line in lines:
			var waiting_on_alarm := false
			for i in _seats.size():
				var seat := _seats[i]
				if seat.is_robot != for_robot or seat.waiting[line] < 0.0:
					continue
				if line == Line.SHIELDS and not alarm_finished[i]:
					waiting_on_alarm = true
					continue
				seat.waiting[line] = -1.0
				return i * LABELS.size() + line
			if waiting_on_alarm:
				return NONE
	return NONE


func _will_fall(ship: ShipState) -> bool:
	_coast.position = ship.body.position
	_coast.velocity = ship.body.velocity
	_coast.clock = 0.0
	for step in FORECAST_STEPS:
		ship.field.move(_coast, FORECAST_SECONDS / FORECAST_STEPS)
		if ship.field.is_captured(_coast.position):
			return true
	return false
