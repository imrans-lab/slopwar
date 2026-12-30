class_name DuelRules
extends RefCounted
## Positions, collisions and verdict for one round.

const HIT_RADIUS := 1.1
const BUMP_RADIUS := 1.7  ## Ships closer than this bounce off each other.
const BUMP_DAMAGE := 4.0
const START_DISTANCE := 9.0  ## The whole orbit must fit the screen, or wrapping round an edge spoils it.
const SUBSTEPS := 2
const VERDICT_DELAY := 2.5  ## Leaves time for the survivor to be lost as well.
const DEEP_SPACE_LIMIT := 180.0
const UNDECIDED := -2

enum TorpedoEnd { ACTIVE, EXPIRED, HIT }

var field := Field.new()
var ships: Array[ShipState] = []
var torpedoes: Array[TorpedoState] = []
var dice := RandomNumberGenerator.new()
var winner := UNDECIDED
var length := 0.0
var timed_out := false
var _since_loss := 0.0


func begin(round_seed: int) -> void:
	dice.seed = round_seed
	for i in ships.size():
		var side := Vector2.LEFT if i == 0 else Vector2.RIGHT
		var at := side * START_DISTANCE
		var velocity := _orbit_velocity(at) if field.has_hole() else Vector2.ZERO
		ships[i].launch(field, at, velocity)


func opponent(index: int) -> ShipState:
	return ships[1 - index]


func move_all(delta: float) -> void:
	length += delta
	for step in SUBSTEPS:
		for ship in ships:
			if ship.is_moving():
				field.move(ship.body, delta / SUBSTEPS)
		for torpedo in torpedoes:
			if torpedo.profile.torpedo_turn > 0.0:
				var target := ships[1] if torpedo.fired_by == ships[0] else ships[0]
				torpedo.steer_toward(target, delta / SUBSTEPS)
			field.move(torpedo.body, delta / SUBSTEPS)


## Ships that touch trade their closing speed, and both shields pay for it.
func bump(on_bump: Callable) -> void:
	var a := ships[0]
	var b := ships[1]
	if not a.is_here() or not b.is_here():
		return
	var gap := b.body.position - a.body.position
	var across := gap.normalized()
	var closing := (a.body.velocity - b.body.velocity).dot(across)
	if gap.length() < BUMP_RADIUS and closing > 0.0:
		a.body.velocity -= across * closing
		b.body.velocity += across * closing
		on_bump.call(a.letter, b.letter)
		a.damage(BUMP_DAMAGE, "bump", b.letter)
		b.damage(BUMP_DAMAGE, "bump", a.letter)


func land_beams() -> void:
	var a := ships[0]
	var b := ships[1]
	var a_hits := a.beam_hits(b)
	var b_hits := b.beam_hits(a)
	if a_hits:
		a.land_beam(b)
	if b_hits:
		b.land_beam(a)


func launch_torpedo(from: ShipState) -> TorpedoState:
	var torpedo := TorpedoState.new(field, from)
	torpedoes.append(torpedo)
	return torpedo


func resolve_torpedo(torpedo: TorpedoState) -> TorpedoEnd:
	var ending := TorpedoEnd.EXPIRED if torpedo.is_spent() else TorpedoEnd.ACTIVE
	for ship in ships:
		if ending == TorpedoEnd.ACTIVE and ship.is_here() and torpedo.can_hit(ship) \
				and torpedo.body.position.distance_to(ship.body.position) < HIT_RADIUS:
			ship.damage(torpedo.profile.torpedo_damage, "torpedo", torpedo.fired_by.letter)
			ending = TorpedoEnd.HIT
			break
	if ending != TorpedoEnd.ACTIVE:
		torpedoes.erase(torpedo)
	return ending


func leave_hyperspace(seat: int) -> void:
	var body := ships[seat].body
	var at := _find_exit(opponent(seat))
	body.position = at
	if field.has_hole():
		var velocity := _orbit_velocity(at)
		body.velocity = -velocity if velocity.dot(body.velocity) < 0.0 else velocity


static func _orbit_velocity(at: Vector2) -> Vector2:
	return at.orthogonal().normalized() * sqrt(Field.GRAVITY / at.length())


## A random spot in full view, clear of the hole and the enemy.
func _find_exit(enemy: ShipState) -> Vector2:
	while true:
		var spot := Vector2(dice.randf_range(-15.0, 15.0), dice.randf_range(-7.5, 7.5))
		if (not field.has_hole() or spot.length() > 7.0) and spot.distance_to(enemy.body.position) > 7.0:
			return spot
	return Vector2.ZERO


func judge(delta: float) -> bool:
	if winner != UNDECIDED:
		return false
	var a_lost := ships[0].is_dead
	var b_lost := ships[1].is_dead
	if a_lost or b_lost:
		_since_loss += delta
		if _since_loss < VERDICT_DELAY:
			return false
		winner = -1 if a_lost and b_lost else (1 if a_lost else 0)
		return true
	if field.has_hole() or length < DEEP_SPACE_LIMIT - 0.000001:
		return false
	length = DEEP_SPACE_LIMIT
	timed_out = true
	winner = -1
	return true


func winner_label() -> String:
	if winner == UNDECIDED:
		return "unfinished"
	return "draw" if winner < 0 else ships[winner].letter
