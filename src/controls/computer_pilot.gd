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
const LAST_CHANCE := 3.6  ## This close, only hyperspace is quick enough.
const LAST_CHANCE_TICKS := 6
const AIM_STEP := 0.08  ## Radians between the headings it tries.
const AIM_TRIES := 30
const AIM_ERROR := 0.05
const CLOSING_SPEED := 3.0
const CRUISE_ENERGY := 20.0  ## Below this it saves energy instead of chasing.
const REFILL_BELOW := 14.0

var round_seed: int
var profile: RobotProfile
var _plan := ""
var _tick := 0
var _dice := RandomNumberGenerator.new()
var _wobble := 0.0
var _next_shot := 0  ## Tick from which it may fire again.
var _transfer := 0
var _climb := Vector2.ZERO  ## Direction away from danger, or zero when safe.
var _hole_jump := false
var _missile_jump := false
var _dodge := Vector2.ZERO
var _check_danger := false
var _lead := 0.0  ## Heading around which it searches for a missile shot.
var _try := 0
var _has_lead := false


func _init(pilot_seed: int, settings: RobotProfile = null) -> void:
	super(COMPUTER, null)
	round_seed = pilot_seed
	_dice.seed = pilot_seed
	profile = RobotProfile.new() if settings == null else settings.copy()


func use_profile(settings: RobotProfile) -> void:
	_check_danger = _check_danger or profile.danger_ticks != settings.danger_ticks or profile.hole_margin != settings.hole_margin \
		or profile.jump_below != settings.jump_below or profile.dodge != settings.dodge
	var pause_changed := profile.fire_pause != settings.fire_pause
	profile = settings.copy()
	_wobble = clampf(_wobble, -profile.aim_error, profile.aim_error)
	if pause_changed and _next_shot > _tick:
		_next_shot = clampi(_next_shot, _tick + profile.fire_pause.x, _tick + profile.fire_pause.y)


func read(me: ShipState, enemy: ShipState, missiles: Array[MissileState]) -> Orders:
	_tick += 1
	var orders := Orders.new()
	if _tick % 60 == 0:
		_wobble = _dice.randf_range(-profile.aim_error, profile.aim_error)
	orders.transfer = _choose_transfer(me)
	if me.jump.is_busy():
		_hole_jump = false
		_missile_jump = false
		_dodge = Vector2.ZERO
		_set_plan("jump")
		return orders
	if _tick % LAST_CHANCE_TICKS == 0:
		_hole_jump = _is_doomed(me)
	if _check_danger or _tick % profile.danger_ticks == 0:
		_check_danger = false
		_climb = _escape(me)
		var threat: MissileState
		if not _hole_jump and (me.shield < profile.jump_below or profile.dodge):
			threat = _incoming_missile(me, missiles)
		_missile_jump = threat != null and me.shield < profile.jump_below
		_dodge = _sidestep(me, threat) if profile.dodge and threat != null else Vector2.ZERO
	orders.hyperspace = (_hole_jump or _missile_jump) and me.energy >= ShipState.JUMP_COST
	var next := "coast"
	if _climb != Vector2.ZERO:
		next = "climb"
		_steer(orders, me, _climb.angle())
		orders.thrust = absf(angle_difference(me.facing, _climb.angle())) < 0.7
	elif _dodge != Vector2.ZERO:
		next = "dodge"
		_steer(orders, me, _dodge.angle())
		orders.thrust = absf(angle_difference(me.facing, _dodge.angle())) < 0.7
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
	var reserve := profile.energy_reserve
	var goal := profile.shield_goal
	if me.shield < REFILL_BELOW and me.shield < goal and me.energy > reserve + 6.0:
		_transfer = 1
	elif me.energy < reserve and me.shield > goal + 4.0:
		_transfer = -1
	elif _transfer == 1 and (me.shield > goal or me.energy < reserve):
		_transfer = 0
	elif _transfer == -1 and (me.shield < goal or me.energy > reserve + 6.0):
		_transfer = 0
	return _transfer


## Sideways and outward from the hole when coasting would lead too close to it.
func _escape(me: ShipState) -> Vector2:
	var path := GravityWell.Body.new(me.body.position, me.body.velocity)
	for look in DANGER_LOOKS:
		if path.position.length() < profile.hole_margin:
			var out := me.body.position.normalized()
			var along := out.orthogonal() if out.orthogonal().dot(me.body.velocity) > 0.0 else -out.orthogonal()
			# Speeding up sideways lifts the orbit. Close in, pushing straight out matters more.
			return (along + out * clampf(6.0 / me.body.position.length(), 0.6, 1.5)).normalized()
		me.field.move(path, LOOK)
	return Vector2.ZERO


func _is_doomed(me: ShipState) -> bool:
	return me.body.position.length() < LAST_CHANCE and me.body.velocity.dot(me.body.position) < 0.0


func _incoming_missile(me: ShipState, missiles: Array[MissileState]) -> MissileState:
	for missile in missiles:
		if not missile.can_hit(me):
			continue
		var shot := GravityWell.Body.new(missile.body.position, missile.body.velocity)
		var prey := GravityWell.Body.new(me.body.position, me.body.velocity)
		for look in DODGE_LOOKS:
			me.field.move(shot, LOOK)
			me.field.move(prey, LOOK)
			if shot.position.distance_to(prey.position) < DuelRules.HIT_RADIUS:
				return missile
	return null


func _sidestep(me: ShipState, threat: MissileState) -> Vector2:
	var across := (threat.body.velocity - me.body.velocity).orthogonal().normalized()
	var side := (me.body.position - threat.body.position).dot(across)
	if absf(side) < 0.2:
		side = me.nose().dot(across)
	return across if side >= 0.0 else -across


## Beams on a clear line, missiles bent around the hole otherwise.
func _attack(orders: Orders, me: ShipState, enemy: ShipState) -> void:
	var gap := enemy.body.position - me.body.position
	var nearest := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, me.body.position, enemy.body.position)
	var is_clear := nearest.length() > Field.HORIZON * 1.1
	var beam := profile.weapon == RobotProfile.Weapon.BOTH or profile.weapon == RobotProfile.Weapon.BEAM
	var missile := profile.weapon == RobotProfile.Weapon.BOTH or profile.weapon == RobotProfile.Weapon.MISSILE
	if missile:
		_search_lead(me, enemy)
	var reserve := profile.energy_reserve if me.shield < profile.shield_goal else ShipState.SHOT_COST
	var may_fire := _tick >= _next_shot and me.energy > reserve
	if beam and is_clear and me.is_beam_ready():
		_steer(orders, me, gap.angle() + _wobble)
		if may_fire and absf(angle_difference(me.facing, gap.angle() + _wobble)) < AIM_ERROR:
			orders.beam = true
			_pause()
	elif missile and _has_lead:
		_steer(orders, me, _lead + _wobble)
		if may_fire and me.is_missile_ready() and absf(angle_difference(me.facing, _lead + _wobble)) < AIM_ERROR:
			orders.missile = true
			_pause()
	else:
		_steer(orders, me, gap.angle())
	var closing := (me.body.velocity - enemy.body.velocity).dot(gap.normalized())
	orders.thrust = is_clear and me.energy > CRUISE_ENERGY and gap.length() > profile.distance \
		and closing < CLOSING_SPEED and absf(angle_difference(me.facing, gap.angle())) < 0.5


func _pause() -> void:
	_next_shot = _tick + _dice.randi_range(profile.fire_pause.x, profile.fire_pause.y)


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
