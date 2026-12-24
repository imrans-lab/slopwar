class_name Duel
extends Node3D
## One round: two ships, their missiles and the black hole, seen from straight above.
## Until begin() is called it only shows the empty field.

signal decided(winner: int)  ## 0 or 1, or -1 when both ships are lost.

const LOUD: Array[String] = ["alarm", "explode", "horizon", "swallow"]  ## The music dips under these.

var _rules := DuelRules.new()
var _pilots: Array[Pilot] = []
var _missile_views: Dictionary[MissileState, Missile] = {}
var _blasts: Array[Explosion] = []
var _shots: Array[Dictionary] = []
var _hits: Array[Dictionary] = []
var _time := 0.0
var _log: SessionLog

@onready var _camera: Camera3D = $Camera
@onready var _hole: ShaderMaterial = ($BlackHole as MeshInstance3D).material_override
@onready var _ships: Array[Ship] = [$ShipA, $ShipB]
@onready var _panels: Array[EnergyPanel] = [$HUD/PanelA, $HUD/PanelB]


func _ready() -> void:
	for i in _ships.size():
		var ship := _ships[i]
		var state := ship.state
		_rules.ships.append(state)
		_shots.append({"beam": 0, "missile": 0})
		_hits.append({"beam": 0, "missile": 0})
		state.sounded.connect(func(label: String) -> void: _sound(label, ship.state.body.position))
		state.logged.connect(func(kind: String, fields: Dictionary) -> void:
			fields["ship"] = ship.letter
			if kind == "ship.shot":
				_shots[i][fields["weapon"]] += 1
			elif kind == "ship.hit" and fields["weapon"] != "bump" and fields["by"] != ship.letter:
				_hits[1 - i][fields["weapon"]] += 1
			_log.event(kind, fields))
		state.fired_missile.connect(_launch_missile.bind(ship))
		state.left_hyperspace.connect(func() -> void:
			ship.state.body.position = _rules.find_exit(_rules.opponent(i)))


## Both ships start in matching circular orbits on opposite sides. The array is read live,
## so a player can change controllers during a round.
func begin(pilots: Array[Pilot], session_log: SessionLog, round_seed: int) -> void:
	_pilots = pilots
	_log = session_log
	_rules.begin(round_seed)
	var starting: Array[Dictionary] = []
	for i in _ships.size():
		_ships[i].visible = true
		var body := _rules.ships[i].body
		var pilot := _pilots[i]
		var entry := {"ship": _ships[i].letter, "device": pilot.device,
			"pilot": "robot" if pilot is ComputerPilot else "human",
			"position": [body.position.x, body.position.y], "velocity": [body.velocity.x, body.velocity.y]}
		var robot := pilot as ComputerPilot
		if robot != null:
			entry["robot_seed"] = robot.round_seed
			entry["robot_level"] = RobotProfile.NAMES[robot.profile.level]
			entry["robot_dials"] = robot.profile.dials()
		starting.append(entry)
	_log.begin_round({"seed": round_seed, "ships": starting})
	($HUD as CanvasLayer).visible = true


func finish(reason: String) -> void:
	if _log != null:
		var ending: Array[Dictionary] = []
		for ship in _rules.ships:
			ending.append({"ship": ship.letter, "shield": ship.shield, "lost_to": ship.lost_to})
		_log.end_round({"winner": _rules.winner_label(), "seconds": _rules.length, "reason": reason, "ships": ending})
		_log = null


func _physics_process(delta: float) -> void:
	_time += delta
	_hole.set_shader_parameter("time", _time)
	if _pilots.is_empty():
		return
	var tick := _log.advance()
	_rules.move_all(delta)
	for i in _ships.size():
		var ship := _rules.ships[i]
		if not ship.check_flight():
			continue
		var orders := _pilots[i].read(ship, _rules.opponent(i), _rules.missiles)
		_log.capture_orders(ship.letter, orders)
		ship.fly(orders, delta)
	_rules.bump(_log_bump)
	_rules.land_beams()
	_update_missiles(delta)
	for ship in _ships:
		if ship.state.is_dead and not ship.state.is_falling and ship.visible:
			_explode(ship)
	for blast in _blasts:
		blast.advance(delta)
	for i in _ships.size():
		_ships[i].show_now(_rules.opponent(i), delta)
		var ship := _rules.ships[i]
		_panels[i].show_ship(ship, _rules.field.well.rate(ship.body.position), _time)
	if _rules.judge(delta):
		_log.event("round.decided", {"winner": _rules.winner_label()})
		decided.emit(_rules.winner)
	if tick % Engine.physics_ticks_per_second == 0:
		var states: Array[Array] = []
		for ship in _rules.ships:
			states.append(ship.log_state())
		_log.checkpoint(states, ship_pools())


func elapsed_seconds() -> float:
	return _rules.length


func ship_pools() -> Array[Dictionary]:
	var pools: Array[Dictionary] = []
	for ship in _rules.ships:
		pools.append({"ship": ship.letter, "energy": ship.energy, "shield": ship.shield})
	return pools


func add_verdict(ships: Array[Dictionary]) -> String:
	for i in ships.size():
		ships[i].merge({"lost_to": _rules.ships[i].lost_to,
			"shots": _shots[i].duplicate(), "hits": _hits[i].duplicate()})
	return _rules.winner_label()


func _log_bump(a: String, b: String) -> void:
	_log.event("ship.bump", {"ships": [a, b]})


func _launch_missile(from: Ship) -> void:
	var state := _rules.launch_missile(from.state)
	var missile := Missile.new(state)
	add_child(missile)
	_missile_views[state] = missile


func _update_missiles(delta: float) -> void:
	for missile: MissileState in _rules.missiles.duplicate():
		if missile.advance(delta):
			_sound("swallow", missile.body.position)
		var view := _missile_views[missile]
		if _rules.resolve_missile(missile):
			_missile_views.erase(missile)
			view.queue_free()
		else:
			view.show_now()


func _explode(ship: Ship) -> void:
	ship.visible = false
	var blast := Explosion.new()
	add_child(blast)
	blast.setup(_rules.field.well, ship.state.body, ship.debris_colour, ship.glow_colour, _rules.dice)
	_blasts.append(blast)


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
