class_name Duel
extends Node3D
## One round: two ships, their missiles and the black hole, seen from straight above.
## Until begin() is called it only shows the empty field.

signal decided(winner: int)  ## 0 or 1, or -1 when both ships are lost.

const HIT_RADIUS := 1.1
const SHIELD_RADIUS := 1.5
const BUMP_RADIUS := 1.7  ## Ships closer than this bounce off each other.
const BUMP_DAMAGE := 4.0
const START_DISTANCE := 9.0  ## The whole orbit must fit the screen, or wrapping round an edge spoils it.
const SUBSTEPS := 2
const VERDICT_DELAY := 2.5  ## Leaves time for the survivor to be lost as well.
const UNDECIDED := -2
const LOUD: Array[String] = ["alarm", "explode", "horizon", "swallow"]  ## The music dips under these.

var _field := Field.new()
var _pilots: Array[Pilot] = []
var _missiles: Array[Missile] = []
var _blasts: Array[Explosion] = []
var _dice := RandomNumberGenerator.new()
var _time := 0.0
var _since_loss := 0.0
var _winner := UNDECIDED
var _log: SessionLog
var _length := 0.0

@onready var _camera: Camera3D = $Camera
@onready var _hole: ShaderMaterial = ($BlackHole as MeshInstance3D).material_override
@onready var _ships: Array[Ship] = [$ShipA, $ShipB]
@onready var _panels: Array[EnergyPanel] = [$HUD/PanelA, $HUD/PanelB]


func _ready() -> void:
	for i in _ships.size():
		var ship := _ships[i]
		ship.sounded.connect(func(label: String) -> void: _sound(label, ship.body.position))
		ship.logged.connect(func(kind: String, fields: Dictionary) -> void:
			fields["ship"] = ship.letter
			_log.event(kind, fields))
		ship.fired_missile.connect(_launch_missile.bind(ship))
		ship.left_hyperspace.connect(func() -> void: ship.body.position = _find_exit(_ships[1 - i]))


## Both ships start in matching circular orbits on opposite sides. The array is read live,
## so a player can change controllers during a round.
func begin(pilots: Array[Pilot], session_log: SessionLog, round_seed: int) -> void:
	_pilots = pilots
	_log = session_log
	_dice.seed = round_seed
	var speed := sqrt(Field.GRAVITY / START_DISTANCE)
	var starting: Array[Dictionary] = []
	for i in _ships.size():
		var side := Vector2.LEFT if i == 0 else Vector2.RIGHT
		_ships[i].launch(_field, side * START_DISTANCE, side.orthogonal() * speed)
		var body := _ships[i].body
		var pilot := _pilots[i]
		var entry := {"ship": _ships[i].letter, "device": pilot.device,
			"pilot": "robot" if pilot is ComputerPilot else "human",
			"position": [body.position.x, body.position.y], "velocity": [body.velocity.x, body.velocity.y]}
		var robot := pilot as ComputerPilot
		if robot != null:
			entry["robot_seed"] = robot.round_seed
		starting.append(entry)
	_log.begin_round({"seed": round_seed, "ships": starting})
	($HUD as CanvasLayer).visible = true


func finish(reason: String) -> void:
	if _log != null:
		var ending: Array[Dictionary] = []
		for ship in _ships:
			ending.append({"ship": ship.letter, "shield": ship.shield, "lost_to": ship.lost_to})
		_log.end_round({"winner": _winner_label(), "seconds": _length, "reason": reason, "ships": ending})
		_log = null


func _physics_process(delta: float) -> void:
	_time += delta
	_hole.set_shader_parameter("time", _time)
	if _pilots.is_empty():
		return
	_length += delta
	var tick := _log.advance()
	_move_all(delta)
	for i in _ships.size():
		var ship := _ships[i]
		if ship.is_dead:
			continue
		if not ship.jump.is_busy() and _field.is_captured(ship.body.position):
			ship.fall()
			continue
		var orders := _pilots[i].read(ship, _ships[1 - i], _missiles)
		_log.capture_orders(ship.letter, orders)
		ship.fly(orders, delta)
	_bump()
	var a := _ships[0]
	var b := _ships[1]
	var a_hits := a.beam_hits(b)
	var b_hits := b.beam_hits(a)
	if a_hits:
		a.land_beam(b)
	if b_hits:
		b.land_beam(a)
	_update_missiles(delta)
	for ship in _ships:
		if ship.is_dead and not ship.is_falling and ship.visible:
			_explode(ship)
	for blast in _blasts:
		blast.advance(delta)
	for i in _ships.size():
		_ships[i].show_now(_ships[1 - i], delta)
		_panels[i].show_ship(_ships[i], _field.well.rate(_ships[i].body.position), _time)
	_judge(delta)
	if tick % Engine.physics_ticks_per_second == 0:
		_log.checkpoint([_ships[0].log_state(), _ships[1].log_state()])


func _move_all(delta: float) -> void:
	for step in SUBSTEPS:
		for ship in _ships:
			if ship.is_moving():
				_field.move(ship.body, delta / SUBSTEPS)
		for missile in _missiles:
			_field.move(missile.body, delta / SUBSTEPS)


## Ships that touch trade their closing speed, and both shields pay for it.
func _bump() -> void:
	var a := _ships[0]
	var b := _ships[1]
	if not a.is_here() or not b.is_here():
		return
	var gap := b.body.position - a.body.position
	var across := gap.normalized()
	var closing := (a.body.velocity - b.body.velocity).dot(across)
	if gap.length() < BUMP_RADIUS and closing > 0.0:
		a.body.velocity -= across * closing
		b.body.velocity += across * closing
		_log.event("ship.bump", {"ships": [a.letter, b.letter]})
		a.damage(BUMP_DAMAGE, "bump", b.letter)
		b.damage(BUMP_DAMAGE, "bump", a.letter)


func _launch_missile(from: Ship) -> void:
	var missile := Missile.new(_field, from)
	add_child(missile)
	_missiles.append(missile)


func _update_missiles(delta: float) -> void:
	for missile: Missile in _missiles.duplicate():
		if missile.advance(delta):
			_sound("swallow", missile.body.position)
		var is_spent := missile.is_spent()
		for ship in _ships:
			if not is_spent and ship.is_here() and missile.can_hit(ship) \
					and missile.body.position.distance_to(ship.body.position) < HIT_RADIUS:
				ship.damage(Missile.DAMAGE, "missile", missile.fired_by.letter)
				is_spent = true
		if is_spent:
			_missiles.erase(missile)
			missile.queue_free()
		else:
			missile.show_now()


func _explode(ship: Ship) -> void:
	ship.visible = false
	var blast := Explosion.new()
	add_child(blast)
	blast.setup(_field.well, ship.body, ship.debris_colour, ship.glow_colour, _dice)
	_blasts.append(blast)


## A random spot in full view, clear of the hole and the enemy.
func _find_exit(enemy: Ship) -> Vector2:
	while true:
		var spot := Vector2(_dice.randf_range(-15.0, 15.0), _dice.randf_range(-7.5, 7.5))
		if spot.length() > 7.0 and spot.distance_to(enemy.body.position) > 7.0:
			return spot
	return Vector2.ZERO


func _judge(delta: float) -> void:
	if _winner != UNDECIDED or not (_ships[0].is_dead or _ships[1].is_dead):
		return
	_since_loss += delta
	if _since_loss >= VERDICT_DELAY:
		var both := _ships[0].is_dead and _ships[1].is_dead
		_winner = -1 if both else (1 if _ships[0].is_dead else 0)
		_log.event("round.decided", {"winner": _winner_label()})
		decided.emit(_winner)


func _winner_label() -> String:
	if _winner == UNDECIDED:
		return "unfinished"
	return "draw" if _winner < 0 else _ships[_winner].letter


## Plays a sound from the side of the screen where it happens.
func _sound(label: String, at: Vector2) -> void:
	var player := AudioStreamPlayer2D.new()
	player.stream = load("res://assets/generated/%s.wav" % label)
	player.bus = &"Loud" if label.get_slice("_", 0) in LOUD else &"Effects"
	player.max_distance = 100000.0  # Pan, but never get quieter.
	player.position = _camera.unproject_position(Field.to_scene(at))
	player.finished.connect(player.queue_free)
	add_child(player)
	player.play()
