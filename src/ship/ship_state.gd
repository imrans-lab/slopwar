class_name ShipState
extends RefCounted
## Flight, weapons, shield and energy on the ship's own clock.

signal fired_torpedo
signal sounded(label: String)
signal logged(kind: String, fields: Dictionary)
signal left_hyperspace  ## The duel must now choose where the ship comes out.

const NOSE := 1.4  ## Distance from the middle to the tip.
const FULL_POOL := 64.0
const START_SHIELD := 32.0
const START_ENERGY := 48.0
const LOW_SHIELD := 16.0
const TRANSFER := 10.0  ## Units moved per second.
const TURN_RATE := 3.2  ## Radians per second.
const THRUST := 4.0
const THRUST_COST := 2.0  ## Energy per second.
const JUMP_COST := 8.0
const TORPEDO_SPACING := 0.15  ## Ship's time between an agent's presses.
const BEAM_TIME := 0.5  ## Distant time, because light is not slowed.
const SHIELD_RADIUS := 1.5
const BUBBLE_TIME := 0.7
const ALARM_GAP := 1.3
const URGENT_GAP := 0.8  ## At zero shield, when the next hit is fatal.

var letter: String
var profile: ShipProfile
var field: Field
var body: GravityWell.Body
var shield := START_SHIELD
var energy := START_ENERGY
var facing := 0.0
var transferring := 0  ## 1 while energy feeds the shield, -1 the other way.
var is_dead := false
var is_falling := false
var lost_to := ""
var jump := JumpState.new()
var thrusting := false
var torpedoes: int
var _jump_held := false
var _torpedo_held := false
var _torpedo_reload_at := 0.0
var _assisted_torpedo_at := 0.0
var _beam_at := 0.0
var _alarm_at := 0.0
var _alarms_left := 0  ## A few alarms per scare, so nobody learns to ignore them.
var _was_low := false
var beam_left := 0.0
var beam_held := false
var _beam_fired := false
var _beam_landed := false
var bubble_left := 0.0


func _init(ship_letter: String, hull: ShipProfile.Kind = ShipProfile.Kind.LANCE) -> void:
	letter = ship_letter
	profile = ShipProfile.new(hull)
	torpedoes = profile.torpedo_rack


func launch(space: Field, at: Vector2, velocity: Vector2) -> void:
	field = space
	body = GravityWell.Body.new(at, velocity)
	facing = velocity.angle() if space.has_hole() else (-at).angle()


func nose() -> Vector2:
	return Vector2.from_angle(facing)


func is_here() -> bool:
	return not is_dead and not jump.is_untouchable()


## True while gravity and momentum still move it.
func is_moving() -> bool:
	return is_falling or (not is_dead and not jump.is_away())


## A checksum row mixes the ship's numeric state and flags.
func log_state() -> Array:
	return [body.position.x, body.position.y, body.velocity.x, body.velocity.y, body.clock,
		facing, shield, energy, transferring, is_dead, is_falling, jump.phase, _jump_held,
		torpedoes, _torpedo_reload_at, _torpedo_held, _assisted_torpedo_at, _beam_at, beam_left, _beam_landed]


## Checks the horizon before the pilot can give orders for this tick.
func check_flight() -> bool:
	if is_dead:
		return false
	if not jump.is_busy() and field.is_captured(body.position):
		fall()
		return false
	if torpedoes < profile.torpedo_rack and body.clock >= _torpedo_reload_at:
		torpedoes = profile.torpedo_rack
	return true


func fly(orders: Orders, delta: float, copilot: CoPilot = null, target: ShipState = null) -> void:
	var own := delta * (1.0 if jump.is_away() else field.well.rate(body.position))
	beam_left -= delta
	beam_held = false
	_beam_fired = false
	bubble_left -= delta
	thrusting = false
	energy = minf(energy + profile.recharge * own, FULL_POOL)
	_transfer(orders.transfer, own)
	_warn()
	if jump.advance(delta):
		left_hyperspace.emit()
		sounded.emit("jump_in")
		logged.emit("ship.hyperspace_in", {"position": [body.position.x, body.position.y]})
	var pressed := orders.hyperspace and not _jump_held
	_jump_held = orders.hyperspace
	_torpedo_held = orders.torpedo_held
	if jump.is_busy():
		return
	if pressed and energy >= JUMP_COST:
		energy -= JUMP_COST
		beam_left = 0.0
		jump.start()
		sounded.emit("jump_out")
		logged.emit("ship.hyperspace_out", {})
		return
	facing = wrapf(facing + orders.turn * TURN_RATE * own, -PI, PI)
	if orders.thrust and energy > THRUST_COST * own:
		thrusting = true
		energy -= THRUST_COST * own
		body.velocity += nose() * THRUST * own
	for tap in orders.torpedo_presses:
		if not _try_torpedo(false):
			break
	beam_held = orders.beam and energy >= profile.beam_cost
	if orders.beam and is_beam_ready():
		_fire_beam(false)
	# Respect manual shots before checking how much energy is left for assisted weapons.
	var can_assist := copilot != null and target != null and target.is_here()
	if can_assist and orders.torpedo_presses == 0 and not _torpedo_held \
			and body.clock >= _assisted_torpedo_at and copilot.wants_torpedo(self, target):
		orders.assisted_torpedo = true
	if orders.assisted_torpedo:
		_try_torpedo(true)
	if can_assist and not orders.beam and copilot.wants_beam(self, target):
		orders.assisted_beam = true
	if orders.assisted_beam and is_beam_ready():
		beam_held = true
		_fire_beam(true)


func _try_torpedo(assisted: bool) -> bool:
	if not is_torpedo_ready():
		return false
	energy -= profile.torpedo_cost
	if profile.torpedo_rack > 0:
		torpedoes -= 1
		_torpedo_reload_at = body.clock + profile.torpedo_reload
	if assisted:
		_assisted_torpedo_at = body.clock + TORPEDO_SPACING
	fired_torpedo.emit()
	_shot("torpedo", assisted)
	return true


func _fire_beam(assisted: bool) -> void:
	energy -= profile.beam_cost
	_beam_at = body.clock + profile.beam_reload
	beam_left = profile.beam_reload if profile.continuous_beam else BEAM_TIME
	_beam_fired = true
	_beam_landed = false
	_shot("beam", assisted)


func _shot(weapon: String, assisted: bool) -> void:
	sounded.emit(weapon)
	var fields := {"weapon": weapon}
	if assisted:
		fields["source"] = "co-pilot"
	logged.emit("ship.shot", fields)


func is_torpedo_ready() -> bool:
	return (profile.torpedo_rack == 0 or torpedoes > 0) and energy >= profile.torpedo_cost


func is_beam_ready() -> bool:
	# Keep the exact short cadence when two half-ticks leave clock just below a reload boundary.
	var clock := body.clock + (0.000001 if profile.continuous_beam else 0.0)
	return clock >= _beam_at and energy >= profile.beam_cost


func _transfer(way: int, own: float) -> void:
	var amount := TRANSFER * own
	if way > 0:
		amount = minf(amount, minf(energy, FULL_POOL - shield))
	else:
		amount = minf(amount, minf(shield, FULL_POOL - energy))
	transferring = way if amount > 0.0 else 0
	shield += amount * transferring
	energy -= amount * transferring


## Sounds the low-shield alarm: three times on going low, again after each hit, and
## faster without a break at zero.
func _warn() -> void:
	var low := shield < LOW_SHIELD
	if low and not _was_low:
		_alarms_left = 3
	_was_low = low
	if not low or body.clock < _alarm_at:
		return
	if shield <= 0.0:
		_alarm_at = body.clock + URGENT_GAP
		sounded.emit("alarm_%s_urgent" % letter)
		logged.emit("ship.shield_alarm", {"shield": shield})
	elif _alarms_left > 0:
		_alarms_left -= 1
		_alarm_at = body.clock + ALARM_GAP
		sounded.emit("alarm_" + letter)
		logged.emit("ship.shield_alarm", {"shield": shield})


## A hit with no shield left destroys the ship.
func damage(amount: float, weapon: String, by: String) -> void:
	sounded.emit("hit")
	if shield <= 0.0:
		is_dead = true
		sounded.emit("explode_" + letter)
	else:
		shield = maxf(0.0, shield - amount * profile.shield_loss)
		bubble_left = BUBBLE_TIME
		_alarms_left = maxi(_alarms_left, 1)
	logged.emit("ship.hit", {"by": by, "weapon": weapon, "shield": shield})
	if is_dead:
		lost_to = weapon
		logged.emit("ship.lost", {"by": by, "cause": lost_to})


func fall() -> void:
	is_dead = true
	is_falling = true
	sounded.emit("horizon")
	lost_to = "horizon"
	logged.emit("ship.lost", {"cause": lost_to})


func beam_active() -> bool:
	return not is_dead and (beam_left > 0.0 or (profile.continuous_beam and beam_held))


func beam_starts_inside_horizon(start: Vector2) -> bool:
	return field.has_hole() and start.length_squared() < Field.HORIZON * Field.HORIZON


## How far a beam outside the horizon reaches: to the target's shield, the hole, or off the screen.
func beam_reach(start: Vector2, target: ShipState) -> float:
	var far := start + nose() * profile.beam_range
	var part := 1.0
	if field.has_hole():
		var hole := Geometry2D.segment_intersects_circle(start, far, Vector2.ZERO, Field.HORIZON)
		if hole >= 0.0:
			part = hole
	if target.is_here():
		var hit := _beam_hit(start, far, target)
		if hit >= 0.0:
			part = minf(part, hit)
	return part * profile.beam_range


func _beam_hit(start: Vector2, far: Vector2, target: ShipState) -> float:
	if start.distance_to(target.body.position) < SHIELD_RADIUS:
		return 0.0
	if start == far:
		return -1.0
	return Geometry2D.segment_intersects_circle(start, far, target.body.position, SHIELD_RADIUS)


## Find both ships' hits before dealing damage, so a hit cannot cancel the other ship's hit.
func beam_hits(target: ShipState) -> bool:
	if is_dead or beam_left <= 0.0 or _beam_landed or not target.is_here():
		return false
	return (not profile.continuous_beam or _beam_fired) and beam_would_hit(target)


func beam_would_hit(target: ShipState) -> bool:
	var start := body.position + nose() * NOSE
	if beam_starts_inside_horizon(start):
		return false
	var reach := beam_reach(start, target)
	if profile.continuous_beam:
		var hit := _beam_hit(start, start + nose() * profile.beam_range, target)
		return hit >= 0.0 and hit * profile.beam_range <= reach
	return _beam_hit(start, start + nose() * reach * 1.001, target) >= 0.0


## A beam does its damage once, the first time it touches.
func land_beam(target: ShipState) -> void:
	_beam_landed = true
	target.damage(profile.beam_damage, "beam", letter)


class JumpState:
	extends RefCounted

	enum Phase { IDLE, OPEN, ENTER, AWAY, EXIT_OPEN, EMERGE, CLOSE }

	const LASTS: Array[float] = [0.0, 0.14, 0.24, 0.9, 0.45, 0.35, 0.0]

	var phase := Phase.IDLE
	var age := 0.0
	var time := 0.0
	var shut_at := -INF


	func start() -> void:
		if phase == Phase.IDLE:
			_enter(Phase.OPEN)


	func _enter(next: Phase) -> void:
		phase = next
		age = 0.0


	## Moves the jump along. Returns true at the moment the ship must be moved to its exit.
	func advance(delta: float) -> bool:
		time += delta
		if phase == Phase.IDLE:
			return false
		age += delta
		if age < LASTS[phase]:
			return false
		if phase == Phase.ENTER or phase == Phase.EMERGE:
			shut_at = time
		_enter(Phase.IDLE if phase == Phase.EMERGE else (phase + 1) as Phase)
		return phase == Phase.EXIT_OPEN


	## True while the ship is out of normal space, so nothing moves it.
	func is_away() -> bool:
		return phase == Phase.AWAY


	## True while too little of the ship is here to hit.
	func is_untouchable() -> bool:
		return phase == Phase.AWAY or phase == Phase.EXIT_OPEN \
			or (phase == Phase.ENTER and age > LASTS[phase] * 0.5) \
			or (phase == Phase.EMERGE and age < LASTS[phase] * 0.5)


	func is_busy() -> bool:
		return phase != Phase.IDLE


	## True while a window is slicing the ship.
	func is_cut() -> bool:
		return phase == Phase.ENTER or phase == Phase.EMERGE


	func engines_lit() -> bool:
		return phase == Phase.OPEN or phase == Phase.ENTER or phase == Phase.EMERGE
