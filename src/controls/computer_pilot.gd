class_name ComputerPilot
extends Pilot
## The computer's hands on the controls. It gives the same orders a player can, and the ship
## treats them the same way. Its aim wobbles and it pauses between shots, so it can be beaten.
## Looking ahead is costly, so each kind of look runs only every few ticks.

signal plan_changed(plan: String)

const LOOK := FlightAssist.LOOK  ## Seconds between the points of a predicted path.
const DANGER_LOOKS := 45  ## 3 seconds of coasting.
const DODGE_LOOKS := 8
const LAST_CHANCE := 3.6  ## This close, only hyperspace is quick enough.
const LAST_CHANCE_TICKS := 6
const AIM_STEP := 0.08  ## Radians between the headings it tries.
const AIM_TRIES := 30
const AIM_ERROR := 0.05
const CLOSING_SPEED := 3.0
const CRUISE_ENERGY := 20.0  ## Below this it saves energy instead of chasing.
const REFILL_BELOW := 14.0
const OPENING_HOLD := 180  ## Ticks, 1.5 seconds. Gives a player time to move before the first shot.

var round_seed: int
var profile: RobotProfile
var _plan := ""
var _tick := 0
var _dice := RandomNumberGenerator.new()
var _wobble := 0.0
var _next_shot := OPENING_HOLD  ## Tick from which it may fire again.
var _burst_left := 0
var _beam_hold_until := 0.0
var _next_torpedo_at := 0.0
var _transfer := 0
var _climb := Vector2.ZERO  ## Direction away from danger, or zero when safe.
var _hole_jump := false
var _torpedo_jump := false
var _dodge := Vector2.ZERO
var _check_danger := false
var _lead := 0.0  ## Heading around which it searches for a torpedo shot.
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


func read(me: ShipState, enemy: ShipState, torpedoes: Array[TorpedoState]) -> Orders:
	_tick += 1
	var orders := Orders.new()
	if _tick % 60 == 0:
		_wobble = _dice.randf_range(-profile.aim_error, profile.aim_error)
	orders.transfer = _choose_transfer(me)
	if me.jump.is_busy():
		if _burst_left > 0 or _beam_hold_until > 0.0:
			_pause()
		_hole_jump = false
		_torpedo_jump = false
		_dodge = Vector2.ZERO
		_set_plan("jump")
		return orders
	if _tick % LAST_CHANCE_TICKS == 0:
		_hole_jump = _is_doomed(me)
	if _check_danger or _tick % profile.danger_ticks == 0:
		_check_danger = false
		_climb = _escape(me)
		var threat: TorpedoState
		if not _hole_jump and (me.shield < profile.jump_below or profile.dodge):
			threat = _incoming_torpedo(me, torpedoes)
		_torpedo_jump = threat != null and me.shield < profile.jump_below
		_dodge = _sidestep(me, threat) if profile.dodge and threat != null else Vector2.ZERO
	orders.hyperspace = (_hole_jump or _torpedo_jump) and me.energy >= ShipState.JUMP_COST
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
	if (_burst_left > 0 or _beam_hold_until > 0.0) and (next != "attack" or orders.hyperspace):
		_pause()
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
	_transfer = FlightAssist.transfer(me, profile.shield_goal, profile.energy_reserve, REFILL_BELOW, _transfer)
	return _transfer


## Sideways and outward from the hole when coasting would lead too close to it.
func _escape(me: ShipState) -> Vector2:
	if not me.field.has_hole():
		return Vector2.ZERO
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
	return me.field.has_hole() and me.body.position.length() < LAST_CHANCE and me.body.velocity.dot(me.body.position) < 0.0


func _incoming_torpedo(me: ShipState, torpedoes: Array[TorpedoState]) -> TorpedoState:
	for torpedo in torpedoes:
		if not torpedo.can_hit(me):
			continue
		var shot := GravityWell.Body.new(torpedo.body.position, torpedo.body.velocity)
		var prey := GravityWell.Body.new(me.body.position, me.body.velocity)
		for look in DODGE_LOOKS:
			me.field.move(shot, LOOK)
			me.field.move(prey, LOOK)
			if shot.position.distance_to(prey.position) < DuelRules.HIT_RADIUS:
				return torpedo
	return null


func _sidestep(me: ShipState, threat: TorpedoState) -> Vector2:
	var across := (threat.body.velocity - me.body.velocity).orthogonal().normalized()
	var side := (me.body.position - threat.body.position).dot(across)
	if absf(side) < 0.2:
		side = me.nose().dot(across)
	return across if side >= 0.0 else -across


## Beams on a clear line, torpedoes bent around the hole otherwise.
func _attack(orders: Orders, me: ShipState, enemy: ShipState) -> void:
	var gap := enemy.body.position - me.body.position
	var is_clear := FlightAssist.beam_path_clear(me, enemy)
	var beam := profile.weapon == RobotProfile.Weapon.BOTH or profile.weapon == RobotProfile.Weapon.BEAM
	var torpedo := profile.weapon == RobotProfile.Weapon.BOTH or profile.weapon == RobotProfile.Weapon.TORPEDO
	if torpedo:
		_search_lead(me, enemy)
	if _burst_left > 0 and (not torpedo or not _has_lead or not me.is_torpedo_ready()):
		_pause()
	var reserve := profile.energy_reserve if me.shield < profile.shield_goal else me.profile.beam_cost
	var in_range := gap.length() <= me.profile.beam_range + ShipState.NOSE + ShipState.SHIELD_RADIUS
	var beam_available := beam and is_clear and in_range
	if _beam_hold_until > 0.0 and (me.body.clock + 0.000001 >= _beam_hold_until or not beam_available or me.energy <= reserve):
		_pause()
	var may_fire := _tick >= _next_shot and me.energy > reserve
	if _beam_hold_until > 0.0:
		_steer(orders, me, gap.angle() + _wobble)
		orders.beam = true
	elif beam_available and _burst_left == 0 and me.is_beam_ready():
		_steer(orders, me, gap.angle() + _wobble)
		if may_fire and absf(angle_difference(me.facing, gap.angle() + _wobble)) < AIM_ERROR:
			orders.beam = true
			if me.profile.robot_beam_hold > 0.0:
				_beam_hold_until = me.body.clock + me.profile.robot_beam_hold
			else:
				_pause()
	elif torpedo and _has_lead:
		_steer(orders, me, _lead + _wobble)
		if may_fire and me.is_torpedo_ready() and me.body.clock >= _next_torpedo_at \
				and absf(angle_difference(me.facing, _lead + _wobble)) < AIM_ERROR:
			if _burst_left == 0:
				_burst_left = profile.torpedo_burst * me.profile.robot_torpedo_burst_scale
				if me.profile.torpedo_rack > 0:
					_burst_left = mini(_burst_left, me.torpedoes)
			orders.torpedo_presses = 1
			_next_torpedo_at = me.body.clock + ShipState.TORPEDO_SPACING
			_burst_left -= 1
			if _burst_left == 0:
				_pause()
	else:
		_steer(orders, me, gap.angle())
	var closing := (me.body.velocity - enemy.body.velocity).dot(gap.normalized())
	orders.thrust = is_clear and me.energy > CRUISE_ENERGY and gap.length() > profile.distance \
		and closing < CLOSING_SPEED and absf(angle_difference(me.facing, gap.angle())) < 0.5


func _pause() -> void:
	_burst_left = 0
	_beam_hold_until = 0.0
	_next_shot = _tick + _dice.randi_range(profile.fire_pause.x, profile.fire_pause.y)


## Flies one trial torpedo, starting with small changes from the last heading that worked.
func _search_lead(me: ShipState, enemy: ShipState) -> void:
	# Truncate to repeat each offset's magnitude on both sides of the last heading.
	@warning_ignore("integer_division")
	var turn := (_try + 1) / 2 * (1 if _try % 2 == 0 else -1)
	var heading := _lead + turn * AIM_STEP
	if FlightAssist.torpedo_would_hit(me, enemy, Vector2.from_angle(heading)):
		_lead = heading
		_has_lead = true
		_try = 0
		return
	_try += 1
	if _try > AIM_TRIES:
		_try = 0
		_has_lead = false
		_lead = (enemy.body.position - me.body.position).angle()
