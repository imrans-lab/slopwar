class_name Duel
extends Node3D
## One round: two ships, their torpedoes and the black hole, seen from straight above.
## Until begin() is called it only shows the empty field.

signal decided(winner: int)  ## 0 or 1, or -1 when both ships are lost.

const LOUD: Array[String] = ["alarm", "explode", "horizon"]  ## The music dips under these.
const TORPEDO_FLASH := preload("res://src/effects/torpedo_flash.gd")
const TORPEDO_ORANGE := Color(1.0, 0.30, 0.015)
const MAX_CAPTURE_SOUNDS := 2
const VOICES: Array[AudioStream] = [
	preload("res://assets/voices/a_jump.ogg"),
	preload("res://assets/voices/a_shields.ogg"),
	preload("res://assets/voices/a_energy.ogg"),
	preload("res://assets/voices/b_jump.ogg"),
	preload("res://assets/voices/b_shields.ogg"),
	preload("res://assets/voices/b_energy.ogg"),
]

var _rules := DuelRules.new()
var _pilots: Array[Pilot] = []
var _copilots: Array[CoPilot] = []
var _torpedo_views: Dictionary[TorpedoState, Torpedo] = {}
var _blasts: Array[Explosion] = []
var _shots: Array[Dictionary] = []
var _hits: Array[Dictionary] = []
var _time := 0.0
var _log: SessionLog
var _warnings := WarningVoices.new()
var _forecast := CourseForecast.new()
var _course_line_enabled := false
var _voices_enabled := true
var _speaking := WarningVoices.NONE
var _speaking_for_robot := false
var _first_alarms: Array[AudioStreamPlayer2D] = [null, null]
var _alarm_started: Array[bool] = [false, false]
var _capture_sounds := 0

@onready var _camera: Camera3D = $Camera
@onready var _hole: ShaderMaterial = ($BlackHole as MeshInstance3D).material_override
@onready var _ships: Array[Ship] = [$ShipA, $ShipB]
@onready var _panels: Array[EnergyPanel] = [$HUD/PanelA, $HUD/PanelB]
@onready var _course_lines: Array[CourseLine] = [$HUD/CourseA, $HUD/CourseB]
@onready var _speech: AudioStreamPlayer = $WarningVoice


func _ready() -> void:
	for i in _ships.size():
		var ship := _ships[i]
		var state := ship.state
		_rules.ships.append(state)
		_shots.append({"beam": 0, "torpedo": 0})
		_hits.append({"beam": 0, "torpedo": 0})
		state.sounded.connect(func(label: String) -> void: _sound(label, ship.state.body.position, i))
		state.logged.connect(func(kind: String, fields: Dictionary) -> void:
			fields["ship"] = ship.letter
			if kind == "ship.shot":
				_shots[i][fields["weapon"]] += 1
			elif kind == "ship.hit" and fields["weapon"] != "bump" and fields["by"] != ship.letter:
				_hits[1 - i][fields["weapon"]] += 1
			_log.event(kind, fields))
		state.fired_torpedo.connect(_launch_torpedo.bind(ship))
		state.left_hyperspace.connect(func() -> void:
			_rules.leave_hyperspace(i)
			_warnings.rearm_jump(i))


## Both ships start in matching circular orbits on opposite sides. The array is read live,
## so a player can change controllers during a round.
func begin(pilots: Array[Pilot], session_log: SessionLog, round_seed: int, copilots: Array[CoPilot] = []) -> void:
	_pilots = pilots
	_copilots = copilots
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
		var opponent := _rules.opponent(i)
		var orders := _pilots[i].read(ship, opponent, _rules.torpedoes)
		var copilot := _active_copilot(i)
		if copilot != null:
			copilot.balance(orders, ship)
		ship.fly(orders, delta, copilot, opponent)
		_log.capture_orders(ship.letter, orders)
	_rules.bump(_log_bump)
	_rules.land_beams()
	_update_torpedoes(delta)
	for ship in _ships:
		if ship.state.is_dead and not ship.state.is_falling and ship.visible:
			_explode(ship)
	for blast in _blasts:
		blast.advance(delta)
	for i in _ships.size():
		_ships[i].show_now(_rules.opponent(i), delta)
		var ship := _rules.ships[i]
		_panels[i].show_ship(ship, _rules.field.well.rate(ship.body.position), _time)
	refresh_copilots()
	if _rules.judge(delta):
		_log.event("round.decided", {"winner": _rules.winner_label()})
		decided.emit(_rules.winner)
	if tick % Engine.physics_ticks_per_second == 0:
		var states: Array[Array] = []
		for ship in _rules.ships:
			states.append(ship.log_state())
		_log.checkpoint(states, ship_pools())
	_update_warning_voices(delta, _update_courses())


func refresh_copilots() -> void:
	for i in _panels.size():
		_panels[i].show_copilot(_active_copilot(i) != null and not _rules.ships[i].is_dead)


func _active_copilot(seat: int) -> CoPilot:
	if _copilots.is_empty() or not _copilots[seat].active:
		return null
	return _copilots[seat]


func set_course_line(enabled: bool) -> void:
	_course_line_enabled = enabled
	if enabled and not _pilots.is_empty():
		_update_courses()
	elif not enabled:
		for line in _course_lines:
			line.hide()


func _update_courses() -> Array[CourseForecast.Result]:
	var courses: Array[CourseForecast.Result] = []
	for i in _rules.ships.size():
		var ship := _rules.ships[i]
		var pilot := _pilots[i]
		var result := CourseForecast.Result.UNAVAILABLE
		if pilot != null and not pilot is ComputerPilot and not ship.is_dead and not ship.jump.is_busy():
			result = _forecast.follow(ship, _course_line_enabled)
		courses.append(result)
		if _course_line_enabled:
			var line := _course_lines[i]
			if result == CourseForecast.Result.UNAVAILABLE:
				line.hide()
			else:
				line.show_course(_camera, _forecast.points, _ships[i].glow_colour, result == CourseForecast.Result.CAPTURED)
	return courses


func set_warning_voices(enabled: bool) -> void:
	_voices_enabled = enabled
	if not enabled:
		_speech.stop()
		_warnings.clear_pending()


func _update_warning_voices(delta: float, courses: Array[CourseForecast.Result]) -> void:
	var alarm_finished: Array[bool] = []
	for i in _rules.ships.size():
		if _rules.ships[i].shield >= WarningVoices.SHIELD_REARM:
			_alarm_started[i] = false
			_first_alarms[i] = null
		alarm_finished.append(_alarm_started[i] and not is_instance_valid(_first_alarms[i]))
	_warnings.observe(_rules.ships, _pilots, courses, delta, _voices_enabled)
	if not _voices_enabled:
		return
	if _speech.playing:
		var seat := _voice_seat(_speaking)
		var pilot := _pilots[seat]
		if _rules.ships[seat].is_dead or pilot == null or (pilot is ComputerPilot) != _speaking_for_robot:
			_speech.stop()
	var speaking := _speaking if _speech.playing else WarningVoices.NONE
	var clip := _warnings.take(alarm_finished, speaking, _speaking_for_robot)
	if clip == WarningVoices.NONE:
		return
	_speaking = clip
	_speaking_for_robot = _pilots[_voice_seat(clip)] is ComputerPilot
	_speech.stop()
	_speech.stream = VOICES[clip]
	_speech.play()
	_log.event("ship.voice_warning", {"ship": _ships[_voice_seat(clip)].letter,
		"warning": WarningVoices.LABELS[clip % WarningVoices.LABELS.size()]})


func _voice_seat(clip: int) -> int:
	# Each ship has one block of clips. Drop the line's offset inside that block.
	@warning_ignore("integer_division")
	return clip / WarningVoices.LABELS.size()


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


func warm_torpedo_effects() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var ship := ShipState.new("a")
	ship.launch(_rules.field, Vector2(5.0, 0.0), Vector2.RIGHT)
	var state := TorpedoState.new(_rules.field, ship)
	state.falling = Field.FALL_TIME
	var at := state.body.position
	var effects: Array[MeshInstance3D] = [Torpedo.new(state, Color.WHITE),
		TORPEDO_FLASH.new(at, Color.WHITE, false, true), TORPEDO_FLASH.new(at, Color.WHITE, true, true)]
	for effect in effects:
		add_child(effect)
	await RenderingServer.frame_post_draw
	for effect in effects:
		effect.queue_free()


func _launch_torpedo(from: Ship) -> void:
	var state := _rules.launch_torpedo(from.state)
	var tint := from.glow_colour if from.letter == "a" else TORPEDO_ORANGE
	var torpedo := Torpedo.new(state, tint)
	add_child(torpedo)
	_torpedo_views[state] = torpedo
	add_child(TORPEDO_FLASH.new(state.body.position, tint, false))


func _update_torpedoes(delta: float) -> void:
	for torpedo: TorpedoState in _rules.torpedoes.duplicate():
		if torpedo.advance(delta):
			_sound("swallow", torpedo.body.position)
		var view := _torpedo_views[torpedo]
		var ending := _rules.resolve_torpedo(torpedo)
		if ending == DuelRules.TorpedoEnd.ACTIVE:
			view.show_now()
		else:
			if ending == DuelRules.TorpedoEnd.HIT:
				add_child(TORPEDO_FLASH.new(torpedo.body.position, view.tint, true))
			_torpedo_views.erase(torpedo)
			view.queue_free()


func _explode(ship: Ship) -> void:
	ship.visible = false
	var blast := Explosion.new()
	add_child(blast)
	blast.setup(_rules.field.well, ship.state.body, ship.debris_colour, ship.glow_colour, _rules.dice)
	_blasts.append(blast)


## Plays a sound from the side of the screen where it happens.
func _sound(label: String, at: Vector2, seat: int = -1) -> void:
	if label == "swallow" and _capture_sounds >= MAX_CAPTURE_SOUNDS:
		return
	var player := AudioStreamPlayer2D.new()
	player.stream = load("res://assets/generated/%s.wav" % label)
	player.bus = &"Loud" if label.get_slice("_", 0) in LOUD else &"Effects"
	player.max_distance = 100000.0  # Pan, but never get quieter.
	player.position = _camera.unproject_position(Field.to_scene(at))
	player.finished.connect(player.queue_free)
	if label == "swallow":
		_capture_sounds += 1
		player.finished.connect(func() -> void: _capture_sounds -= 1)
	add_child(player)
	player.play()
	if seat >= 0 and label.begins_with("alarm_") and not _alarm_started[seat]:
		_alarm_started[seat] = true
		_first_alarms[seat] = player
