class_name ComputerPilot
extends Pilot
## The computer's hands on the controls. It gives the same orders a player can, and the ship
## treats them the same way. Its aim wobbles and it pauses between shots, so it can be beaten.
## Looking ahead is costly, so each kind of look runs only every few ticks.

signal plan_changed(plan: String)

const LOOK := 1.0 / 15.0  ## Seconds between the points of a predicted path.
const DANGER_LOOKS := 45  ## 3 seconds of coasting.
const AIM_LOOKS := 60  ## 4 seconds of missile flight.
const DODGE_LOOKS := 8
const SAFE_DISTANCE := 5.0  ## It climbs away when it would coast closer to the hole than this.
const LAST_CHANCE := 3.6  ## This close, only hyperspace is quick enough.
const AIM_STEP := 0.08  ## Radians between the headings it tries.
const AIM_TRIES := 30
const AIM_ERROR := 0.05
const WOBBLE := 0.07
const CLOSE_ENOUGH := 9.0
const CLOSING_SPEED := 3.0
const CRUISE_ENERGY := 20.0  ## Below this it saves energy instead of chasing.
const RESERVE := ShipState.JUMP_COST + 2.0
const LOW_SHIELD := 14.0
const GOOD_SHIELD := 24.0

var round_seed: int
var _plan := ""
var _tick := 0
var _dice := RandomNumberGenerator.new()
var _wobble := 0.0
var _next_shot := 0  ## Tick from which it may fire again.
var _transfer := 0
var _climb := Vector2.ZERO  ## Direction away from danger, or zero when safe.
var _must_jump := false
var _lead := 0.0  ## Heading around which it searches for a missile shot.
var _try := 0
var _has_lead := false


func _init(pilot_seed: int) -> void:
	super(COMPUTER, null)
	round_seed = pilot_seed
	_dice.seed = pilot_seed


func read(me: ShipState, enemy: ShipState, missiles: Array[MissileState]) -> Orders:
	_tick += 1
	var orders := Orders.new()
	if _tick % 60 == 0:
		_wobble = _dice.randf_range(-WOBBLE, WOBBLE)
	orders.transfer = _choose_transfer(me)
	if me.jump.is_busy():
		_must_jump = false
		_set_plan("jump")
		return orders
	if _tick % 6 == 0:
		_must_jump = _is_doomed(me) or (me.shield < LOW_SHIELD and _is_about_to_be_hit(me, missiles))
		_climb = _escape(me)
	orders.hyperspace = _must_jump and me.energy >= ShipState.JUMP_COST
	var next := "coast"
	if _climb != Vector2.ZERO:
		next = "climb"
		_steer(orders, me, _climb.angle())
		orders.thrust = absf(angle_difference(me.facing, _climb.angle())) < 0.7
	elif enemy.is_here():
		next = "attack"
		_attack(orders, me, enemy)
	_set_plan("jump" if orders.hyperspace else next)
	return orders


func _set_plan(next: String) -> void:
	if next != _plan:
		_plan = next
		plan_changed.emit(next)


func _steer(orders: Orders, me: ShipState, heading: float) -> void:
	orders.turn = clampf(angle_difference(me.facing, heading) * 5.0, -1.0, 1.0)


## Feeds a failing shield, but keeps enough energy to jump.
func _choose_transfer(me: ShipState) -> int:
	if _climb != Vector2.ZERO and me.energy < ShipState.JUMP_COST and me.shield > 4.0:
		return -1  # A shield is no use inside the hole.
	if me.shield < LOW_SHIELD and me.energy > RESERVE + 6.0:
		_transfer = 1
	elif me.energy < RESERVE and me.shield > GOOD_SHIELD + 4.0:
		_transfer = -1
	elif _transfer == 1 and (me.shield > GOOD_SHIELD or me.energy < RESERVE):
		_transfer = 0
	elif _transfer == -1 and (me.shield < GOOD_SHIELD or me.energy > RESERVE + 6.0):
		_transfer = 0
	return _transfer


## Sideways and outward from the hole when coasting would lead too close to it.
func _escape(me: ShipState) -> Vector2:
	var path := GravityWell.Body.new(me.body.position, me.body.velocity)
	for look in DANGER_LOOKS:
		if path.position.length() < SAFE_DISTANCE:
			var out := me.body.position.normalized()
			var along := out.orthogonal() if out.orthogonal().dot(me.body.velocity) > 0.0 else -out.orthogonal()
			# Speeding up sideways lifts the orbit. Close in, pushing straight out matters more.
			return (along + out * clampf(6.0 / me.body.position.length(), 0.6, 1.5)).normalized()
		me.field.move(path, LOOK)
	return Vector2.ZERO


func _is_doomed(me: ShipState) -> bool:
	return me.body.position.length() < LAST_CHANCE and me.body.velocity.dot(me.body.position) < 0.0


func _is_about_to_be_hit(me: ShipState, missiles: Array[MissileState]) -> bool:
	for missile in missiles:
		if not missile.can_hit(me):
			continue
		var shot := GravityWell.Body.new(missile.body.position, missile.body.velocity)
		var prey := GravityWell.Body.new(me.body.position, me.body.velocity)
		for look in DODGE_LOOKS:
			me.field.move(shot, LOOK)
			me.field.move(prey, LOOK)
			if shot.position.distance_to(prey.position) < DuelRules.HIT_RADIUS:
				return true
	return false


## Beams on a clear line, missiles bent around the hole otherwise.
func _attack(orders: Orders, me: ShipState, enemy: ShipState) -> void:
	var gap := enemy.body.position - me.body.position
	var nearest := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, me.body.position, enemy.body.position)
	var is_clear := nearest.length() > Field.HORIZON * 1.1
	_search_lead(me, enemy)
	var may_fire := _tick >= _next_shot and me.energy > (RESERVE if me.shield < GOOD_SHIELD else ShipState.SHOT_COST)
	if is_clear and me.is_beam_ready():
		_steer(orders, me, gap.angle() + _wobble)
		if may_fire and absf(angle_difference(me.facing, gap.angle() + _wobble)) < AIM_ERROR:
			orders.beam = true
			_pause()
	elif _has_lead:
		_steer(orders, me, _lead + _wobble)
		if may_fire and me.is_missile_ready() and absf(angle_difference(me.facing, _lead + _wobble)) < AIM_ERROR:
			orders.missile = true
			_pause()
	else:
		_steer(orders, me, gap.angle())
	var closing := (me.body.velocity - enemy.body.velocity).dot(gap.normalized())
	orders.thrust = is_clear and me.energy > CRUISE_ENERGY and gap.length() > CLOSE_ENOUGH \
		and closing < CLOSING_SPEED and absf(angle_difference(me.facing, gap.angle())) < 0.5


func _pause() -> void:
	_next_shot = _tick + _dice.randi_range(70, 190)


## Flies one trial missile, starting with small changes from the last heading that worked.
func _search_lead(me: ShipState, enemy: ShipState) -> void:
	# Truncate to repeat each offset's magnitude on both sides of the last heading.
	@warning_ignore("integer_division")
	var turn := (_try + 1) / 2 * (1 if _try % 2 == 0 else -1)
	var heading := _lead + turn * AIM_STEP
	var shot := MissileState.launched_from(me, Vector2.from_angle(heading))
	var prey := GravityWell.Body.new(enemy.body.position, enemy.body.velocity)
	for look in AIM_LOOKS:
		me.field.move(shot, LOOK)
		me.field.move(prey, LOOK)
		if shot.position.distance_to(prey.position) < DuelRules.HIT_RADIUS:
			_lead = heading
			_has_lead = true
			_try = 0
			return
		if me.field.is_captured(shot.position):
			break
	_try += 1
	if _try > AIM_TRIES:
		_try = 0
		_has_lead = false
		_lead = (enemy.body.position - me.body.position).angle()
