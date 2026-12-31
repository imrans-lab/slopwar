class_name Game
extends Node
## Runs the match: seats two players, plays round after round, keeps score, pauses.

const DUEL := preload("res://src/game/duel.tscn")
const MISSIONS: Array[PackedScene] = [
	preload("res://src/story/mission_one.tscn"),
	preload("res://src/story/mission_two.tscn"),
]
const OVERWORLD := preload("res://src/story/overworld/overworld.tscn")
const NAMES: Array[String] = ["Ship A", "Ship B"]
const SETTINGS_FILE := "user://settings.cfg"
const AGENT_SERVER := "res://src/mcp/mcp_http.gd"
const NEXT_ROUND_DELAY := 2.5
const TWIN_WINDOW_USEC := 80_000
const MOVE_BUTTONS: Dictionary[Vector2i, JoyButton] = {
	Vector2i.UP: JOY_BUTTON_DPAD_UP, Vector2i.DOWN: JOY_BUTTON_DPAD_DOWN,
	Vector2i.LEFT: JOY_BUTTON_DPAD_LEFT, Vector2i.RIGHT: JOY_BUTTON_DPAD_RIGHT,
}

var _pilots: Array[Pilot] = [null, null]
var _copilots: Array[CoPilot] = [CoPilot.new(), CoPilot.new()]
var _controls := Controls.new()
var _settings := ConfigFile.new()
var _map := Field.Map.BLACK_HOLE
var _hulls: Array[ShipProfile.Kind] = [ShipProfile.Kind.LANCE, ShipProfile.Kind.BASTION]
var _warning_voices := true
var _course_line := false
var _robot_levels: Array[RobotProfile.Level] = [RobotProfile.Level.NORMAL, RobotProfile.Level.NORMAL]
var _score: Array[int] = [0, 0]
var _match_round := 0
var _round_result_text := ""
var _log := SessionLog.new()
var _duel: Duel
var _story: CampaignScene
var _campaign: CampaignProgress
var _is_playing := false
var _start_notice := ""
var _start_sticks: Dictionary[int, bool] = {}
var _options_paused_round := false
var _pad_press_usec: Dictionary[int, int] = {}
var _waiting_pads: Dictionary[int, int] = {}
var _menu_pad_device: Dictionary[JoyButton, int] = {}
var _menu_pad_usec: Dictionary[JoyButton, int] = {}
var _pad_names: Dictionary[int, String] = {}
var _mark_until := 0
var _agent_notice_ships := 0
var _frame_at := 0
var _agent: RefCounted
var _round_report: Dictionary = {}

@onready var _title: Label = $HUD/Title
@onready var _message: Label = $HUD/Message
@onready var _help: ControlsPanel = $HUD/Help
@onready var _score_label: Label = $HUD/Score
@onready var _mark: Label = $HUD/Mark


func _ready() -> void:
	var refresh := DisplayServer.screen_get_refresh_rate()
	if refresh > 0.0:
		Engine.max_fps = roundi(refresh)
	_log.start()
	_controls.load_saved()
	_load_robot_levels()
	_warning_voices = _settings.get_value("audio", "warning_voices", true) != false
	_course_line = _settings.get_value("display", "course_line", false) == true
	var screen := Vector2i.ZERO if DisplayServer.get_name() == "headless" else DisplayServer.screen_get_size()
	_log.event("session.start", {"version": ProjectSettings.get_setting("application/config/version", ""),
		"godot": Engine.get_version_info()["string"], "system": OS.get_name(),
		"gpu": RenderingServer.get_video_adapter_name(), "screen": [screen.x, screen.y],
		"mark": _mark_shortcuts(), "order_fields": SessionLog.ORDER_FIELDS})
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	for device in Input.get_connected_joypads():
		_on_joy_connection_changed(device, true)
	_controls.changed.connect(_record_controls)
	var desktop := OS.has_feature("pc") and not OS.has_feature("web")
	_help.setup(_controls, _robot_levels, _copilots, _hulls, desktop, not OS.has_feature("web") and not OS.has_feature("ios"))
	_help.level_changed.connect(_set_robot_level)
	_help.map_changed.connect(_set_map)
	_help.hull_changed.connect(_set_hull)
	_help.start_ship_changed.connect(_change_start_ship)
	_help.warning_voices_changed.connect(_set_warning_voices)
	_help.course_line_changed.connect(_set_course_line)
	_help.copilot_permission_changed.connect(_set_copilot_permission)
	_help.closed.connect(_close_options)
	_help.fullscreen_requested.connect(_toggle_fullscreen)
	_help.end_requested.connect(_end_from_options)
	_help.quit_requested.connect(get_tree().quit)
	if desktop:
		_help.agent_access_changed.connect(_set_agent_access)
		if _settings.get_value("agent", "enabled", false) == true:
			_apply_agent_access(true)
	_show_lobby()
	_duel.warm_weapon_effects()


func _exit_tree() -> void:
	_stop_agent()
	if is_instance_valid(_duel):
		_duel.finish("quit")
	_log.stop()


func _input(event: InputEvent) -> void:
	if _controls.was_menu_press(event):
		# Story measures a hold up to the same release that clears the menu latch.
		if _story != null and _story.is_scene() and not get_tree().paused and not event.is_echo():
			_story_input(event)
		get_viewport().set_input_as_handled()
		return
	if not _is_playing and not _help.is_editing and event is not InputEventJoypadMotion \
			and event.is_pressed() and not event.is_echo():
		_resolve_start_sticks()
	# Only the seated pilot can give Start its scene meaning. Ignore a Steam
	# mirror before it can take the pause path or claim the twin-press latch.
	if _story != null and _story.is_scene() and _is_press(event, [], [JOY_BUTTON_START]) \
			and _seat_for_device(event.device) != 0:
		_consume_menu_press(event)
		return
	if _menu_pad_echo(event):
		_consume_menu_press(event)
		return
	if _help.is_editing:
		_consume_menu_press(event)
		_help.handle(event)
		return
	if _is_press(event, [KEY_TAB], [JOY_BUTTON_BACK]):
		_consume_menu_press(event)
		_open_options(event.device if event is InputEventJoypadButton else -1)
		return
	if not _is_playing and _help.story_selected():
		var story_device := Pilot.joining_device(event, _controls, true)
		if _is_press(event, [KEY_ENTER, KEY_KP_ENTER], [JOY_BUTTON_START]) or story_device != Pilot.NO_DEVICE:
			_consume_menu_press(event)
			if story_device == Pilot.NO_DEVICE:
				story_device = event.device if event is InputEventJoypadButton else Pilot.LEFT_KEYS
			_start_story(story_device)
			return
	if not _is_playing and _is_press(event, [KEY_ENTER, KEY_KP_ENTER], [JOY_BUTTON_START]):
		_consume_menu_press(event)
		_start_match()
		return
	if _story != null and _story.is_scene() and not get_tree().paused and _story_input(event):
		_consume_menu_press(event)
		return
	if _is_press(event, [KEY_ESCAPE, KEY_P], [JOY_BUTTON_START]):
		_consume_menu_press(event)
		if _is_playing and null not in _pilots:
			get_tree().paused = not get_tree().paused
			if not get_tree().paused:
				_reset_torpedo_inputs()
			_refresh()
		return
	if _is_playing and not get_tree().paused and (_story == null or not _story.is_scene()):
		for pilot in _pilots:
			if pilot != null and pilot.device != Pilot.COMPUTER:
				pilot.note_torpedo_input(event)
	var device := Pilot.joining_device(event, _controls, not _is_playing)
	if device != Pilot.NO_DEVICE and (not _is_playing or (null in _pilots and _seat_for_device(device) < 0)):
		_consume_menu_press(event)
	if device >= 0:
		_pad_press_usec[device] = Time.get_ticks_usec()
		_seat_pad(device)
	elif device != Pilot.NO_DEVICE:
		_seat(device, -1 if _is_playing else _help.start_seat())
	elif _is_press(event, [KEY_F3], []):
		_add_robot_from_input(0)
	elif _is_press(event, [KEY_F4], []):
		_add_robot_from_input(1)
	elif _is_press(event, [], [JOY_BUTTON_Y]):
		if not _is_playing:
			_consume_menu_press(event)
		_add_robot_from_input(_pilots.find(null))
	elif not _is_playing and _is_press(event, [], [JOY_BUTTON_B]):
		_consume_menu_press(event)
		_leave_start_seat(event.device)
	elif OS.has_feature("pc") and _is_press(event, [KEY_F11], []):
		_toggle_fullscreen()
	elif not _is_playing and _move_at_start(event):
		_consume_menu_press(event)
	elif (_controls.is_key_free(KEY_F12) and _is_press(event, [KEY_F12], [])) \
			or (_controls.is_free(JOY_BUTTON_RIGHT_STICK) and _is_press(event, [], [JOY_BUTTON_RIGHT_STICK])):
		_log.flush_orders()
		if _log.event("mark"):
			_agent_notice_ships = 0
			_mark.text = "Marked"
			_mark_until = Time.get_ticks_msec() + 850
			_mark.show()


func _consume_menu_press(event: InputEvent) -> void:
	_controls.hold_menu_press(event)
	get_viewport().set_input_as_handled()


## Steam may deliver one press from both a virtual and a physical controller.
func _menu_pad_echo(event: InputEvent) -> bool:
	if event is not InputEventJoypadButton or not event.is_pressed():
		return false
	var button := (event as InputEventJoypadButton).button_index
	var accepted := button in [JOY_BUTTON_START, JOY_BUTTON_BACK]
	if _help.is_editing:
		accepted = _help.accepts_pad(event.device)
	elif not _is_playing:
		accepted = accepted or button == JOY_BUTTON_Y or (button == JOY_BUTTON_B and _seat_for_device(event.device) >= 0)
		accepted = accepted or (button == JOY_BUTTON_A and _help.story_selected())
	elif _story != null and _story.is_scene() and button == JOY_BUTTON_A:
		accepted = _seat_for_device(event.device) == 0
	return _check_menu_twin(event.device, button, accepted)


func _check_menu_twin(device: int, control: JoyButton, accepted: bool) -> bool:
	var now := Time.get_ticks_usec()
	var other := _menu_pad_device[control] if _menu_pad_device.has(control) else Pilot.NO_DEVICE
	if other >= 0 and now - _menu_pad_usec[control] <= TWIN_WINDOW_USEC and _opposite_pads(device, other):
		return true
	if accepted:
		_menu_pad_device[control] = device
		_menu_pad_usec[control] = now
	return false


func _move_at_start(event: InputEvent) -> bool:
	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		if motion.axis not in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
			return false
		_start_sticks[event.device] = true
		return true
	var direction := _help.start_direction(event)
	if direction == Vector2i.ZERO:
		return false
	if event is InputEventJoypadButton:
		_move_start_pad(event.device, direction)
	else:
		_help.move_at_start(direction)
	return true


func _move_start_pad(device: int, direction: Vector2i) -> void:
	if not _check_menu_twin(device, MOVE_BUTTONS[direction], true):
		_help.move_at_start(direction)


func _resolve_start_sticks() -> void:
	for device: int in _start_sticks:
		var direction := _help.start_stick_direction(device)
		if direction != Vector2i.ZERO:
			_move_start_pad(device, direction)
	_start_sticks.clear()


func _open_options(device: int) -> void:
	_waiting_pads.clear()
	_start_sticks.clear()
	_options_paused_round = _is_playing and not get_tree().paused
	if _is_playing:
		get_tree().paused = true
	_help.open(device, _story != null)
	_refresh()


func _close_options(resume: bool) -> void:
	_hide_options()
	if (resume or _options_paused_round) and _is_playing and null not in _pilots:
		_reset_torpedo_inputs()
		get_tree().paused = false
	_options_paused_round = false
	_refresh()


func _end_from_options() -> void:
	_hide_options()
	_options_paused_round = false
	_show_lobby()


func _hide_options() -> void:
	_controls.hold_menu_axes(Input.get_connected_joypads())
	_help.close()


func _process(_delta: float) -> void:
	var frame_at := Time.get_ticks_usec()
	if _is_playing and not get_tree().paused:
		if _frame_at != 0:
			_log.note_frame(frame_at - _frame_at)
		_frame_at = frame_at
	else:
		_frame_at = 0
	if _mark.visible and Time.get_ticks_msec() >= _mark_until:
		_mark.hide()
	_resolve_start_sticks()
	if _waiting_pads.is_empty():
		return
	var now := Time.get_ticks_usec()
	for device: int in _waiting_pads.keys():
		if now - _pad_press_usec[device] > TWIN_WINDOW_USEC:
			var preferred := _waiting_pads[device]
			_waiting_pads.erase(device)
			_seat(device, preferred)
			if null not in _pilots:
				return  # Filling the match clears any remaining requests.


func _is_press(event: InputEvent, keys: Array[Key], buttons: Array[JoyButton]) -> bool:
	if not event.is_pressed() or event.is_echo():
		return false
	if event is InputEventKey:
		return (event as InputEventKey).physical_keycode in keys
	return event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index in buttons


## Lets the computer play the ship, if nobody has it yet.
func _seat_computer(seat: int, profile: RobotProfile = null) -> void:
	if seat >= 0 and _pilots[seat] == null:
		var robot := _new_robot(seat, profile)
		var details := {"ship": "ab"[seat]}
		if _is_playing:
			details["seed"] = robot.round_seed
			details["robot_level"] = RobotProfile.NAMES[robot.profile.level]
			details["robot_dials"] = robot.profile.dials()
		_log.event("robot.added", details)
		_fill(seat, robot)


func _add_robot_from_input(seat: int) -> void:
	if _story != null or seat < 0 or _pilots[seat] != null:
		return
	_seat_computer(seat)
	if not _is_playing:
		_log_setting(NAMES[seat], "Open", "Robot: " + _help.robot_level(seat))


func _new_robot(seat: int, profile: RobotProfile = null) -> ComputerPilot:
	var robot := ComputerPilot.new(randi(), RobotProfile.new(_robot_levels[seat]) if profile == null else profile)
	robot.plan_changed.connect(func(plan: String) -> void:
		_log.event("robot.plan", {"ship": "ab"[seat], "plan": plan}))
	return robot


func _load_robot_levels() -> void:
	var result := _settings.load(SETTINGS_FILE)
	if result != OK:
		if result != ERR_FILE_NOT_FOUND:
			push_warning("Could not read robot settings: " + error_string(result))
		return
	for i in _robot_levels.size():
		var saved: Variant = _settings.get_value("robots", "ab"[i], "Normal")
		var level := RobotProfile.NAMES.find(saved)
		if level >= 0:
			_robot_levels[i] = level as RobotProfile.Level


func _change_start_ship(seat: int, step: int) -> void:
	var pilot := _pilots[seat]
	var robot := pilot as ComputerPilot
	if pilot != null and robot == null:
		return
	var current := 0 if robot == null else int(robot.profile.level) + 1
	var next := posmod(current + step, RobotProfile.NAMES.size() + 1)
	var before := "Open" if robot == null else "Robot: " + robot.profile.label()
	var after := "Open"
	if next == 0:
		_vacate(seat)
	else:
		var level := (next - 1) as RobotProfile.Level
		after = "Robot: " + RobotProfile.NAMES[level]
		_save_robot_level(seat, level)
		if robot == null:
			_seat_computer(seat)
		else:
			robot.use_profile(RobotProfile.new(level))
	_log_setting(NAMES[seat], before, after)
	_refresh()


func _save_robot_level(seat: int, level: RobotProfile.Level) -> void:
	_robot_levels[seat] = level
	_settings.set_value("robots", "ab"[seat], RobotProfile.NAMES[level])
	_save_settings()


func _set_robot_level(seat: int, level: RobotProfile.Level) -> void:
	var before := _help.robot_level(seat)
	_save_robot_level(seat, level)
	var name_of_level := RobotProfile.NAMES[level]
	var robot := _pilots[seat] as ComputerPilot
	if robot != null:
		robot.use_profile(RobotProfile.new(level))
		if _is_playing:
			_log.event("robot.profile", {"ship": "ab"[seat], "robot_level": name_of_level,
				"robot_dials": robot.profile.dials()})
	_log_setting(NAMES[seat] + " robot", before, name_of_level)
	_refresh()


func _save_settings() -> Error:
	var result := _settings.save(SETTINGS_FILE)
	if result != OK:
		push_warning("Could not save settings: " + error_string(result))
	else:
		_help.show_agent_save_status(true)
	return result


func _set_agent_access(enabled: bool) -> void:
	var before: bool = _settings.get_value("agent", "enabled", false) == true
	_apply_agent_access(enabled)
	_settings.set_value("agent", "enabled", enabled)
	_help.show_agent_save_status(_save_settings() == OK)
	_log_setting("Agent access", before, enabled)
	_refresh()


func _set_hull(seat: int, hull: ShipProfile.Kind) -> void:
	_log_setting("hull_%s" % "ab"[seat], ShipProfile.NAMES[_hulls[seat]], ShipProfile.NAMES[hull])
	_hulls[seat] = hull


func _set_map(layout: Field.Map) -> void:
	_log_setting("map", Field.MAP_NAMES[_map], Field.MAP_NAMES[layout])
	_map = layout
	_duel.set_map(_map)
	_help.show_map(_map)


func _set_warning_voices(enabled: bool) -> void:
	var before := _warning_voices
	_warning_voices = enabled
	_duel.set_warning_voices(enabled)
	_settings.set_value("audio", "warning_voices", enabled)
	_save_settings()
	_log_setting("Warning voices", before, enabled)
	_refresh()


func _set_course_line(enabled: bool) -> void:
	var before := _course_line
	_course_line = enabled
	_duel.set_course_line(enabled)
	_settings.set_value("display", "course_line", enabled)
	_save_settings()
	_log_setting("Course line", before, enabled)
	_refresh()


func _log_setting(setting: String, before: Variant, after: Variant) -> void:
	if before != after:
		_log.event("setting.changed", {"name": setting, "old": before, "new": after})


func _record_controls(bindings: Array[PackedInt32Array], previous: Array[PackedInt32Array]) -> void:
	_log.event("controls.changed", {"name": "Controls", "old": previous, "new": bindings,
		"mark": _mark_shortcuts(), "bindings": bindings})


func _apply_agent_access(enabled: bool) -> void:
	_stop_agent()
	var status := "Off"
	var address := ""
	if enabled:
		# Load by path so the portable export can omit the entire server.
		var script := load(AGENT_SERVER) as GDScript
		var result: int = ERR_CANT_CREATE
		if script != null and script.can_instantiate():
			_agent = script.new()
			var identity := {"name": "Slopwar", "version": ProjectSettings.get_setting("application/config/version", "")}
			result = _agent.call("start", _agent_tool, _log_agent_request, identity)
		if result == OK:
			get_tree().process_frame.connect(Callable(_agent, "poll"))
			status = "On"
			address = str(_agent.call("address"))
		else:
			status = "Port unavailable"
			_agent = null
			_log.event("agent.listen_failed", {"reason": error_string(result)})
	_help.show_agent_access(enabled, status, address)


func _stop_agent() -> void:
	if _agent != null:
		get_tree().process_frame.disconnect(Callable(_agent, "poll"))
		_agent.call("stop")
		_agent = null
		for seat in _copilots.size():
			_clear_copilot(seat)


func _log_agent_request(method: String, status: int, reason: String) -> void:
	_log.event("agent.request", {"method": method, "status": status, "reason": reason})


func _agent_tool(tool: String, arguments: Dictionary) -> Dictionary:
	match tool:
		"match_status": return _match_status()
		"set_robot": return _set_agent_robot(arguments)
		"set_copilot": return _set_agent_copilot(arguments)
		"round_result": return _round_report
		"round_reported":
			if is_same(_round_report, arguments): _round_report = {}
	return {}


func _copilot_eligible(seat: int) -> bool:
	var pilot := _pilots[seat]
	return _story == null and _is_playing and _agent != null and _copilots[seat].allowed and pilot != null \
		and not pilot is ComputerPilot and _pilots[1 - seat] is ComputerPilot


func _clear_copilot(seat: int) -> void:
	var copilot := _copilots[seat]
	if copilot.active:
		copilot.clear_orders()
		_log.event("copilot.orders_cleared", {"ship": "ab"[seat]})


func _set_copilot_permission(seat: int, enabled: bool) -> void:
	var before := _copilots[seat].allowed
	_copilots[seat].allowed = enabled
	_log_setting("Co-pilot " + "AB"[seat], before, enabled)
	_refresh()


func _set_agent_copilot(arguments: Dictionary) -> Dictionary:
	var letter: Variant = arguments.get("ship")
	if not letter is String or letter not in ["a", "b"]:
		return {"error": "ship must be a or b"}
	var seat := 0 if letter == "a" else 1
	if _help.is_editing:
		return {"error": "A person has Options open. Try again soon."}
	if not _copilot_eligible(seat):
		return {"error": "The ship needs a human pilot with Co-pilot permission and a robot opponent"}
	var copilot := _copilots[seat]
	var before := copilot.status()
	var changes := arguments.duplicate()
	changes.erase("ship")
	var problem := copilot.configure(changes)
	if not problem.is_empty():
		return {"error": problem}
	var after := copilot.status()
	if after != before:
		_log.event("copilot.orders", {"ship": letter, "old": before, "new": after})
	_duel.refresh_copilots()
	return after.merged({"ship": letter})


func _set_agent_robot(arguments: Dictionary) -> Dictionary:
	if _story != null:
		return {"error": "Story uses a fixed opponent"}
	for key: String in arguments:
		if key not in ["ship", "level", "dials"]: return {"error": "Use ship, level and dials"}
	var letter: Variant = arguments.get("ship")
	if not letter is String or letter not in ["a", "b"]: return {"error": "ship must be a or b"}
	var seat := 0 if letter == "a" else 1
	var robot := _pilots[seat] as ComputerPilot
	if robot == null and (_is_playing or _pilots[seat] != null):
		return {"error": "Choose an existing robot or an empty lobby seat"}
	if _help.is_editing:
		return {"error": "A person has Options open. Try again soon."}
	var profile := RobotProfile.new(_robot_levels[seat]) if robot == null else robot.profile.copy()
	if arguments.has("level"):
		var level := RobotProfile.NAMES.find(arguments["level"])
		if level < 0: return {"error": "level must be Easy, Normal, Hard or Extreme"}
		profile = RobotProfile.new(level as RobotProfile.Level)
	var changes: Variant = arguments.get("dials", {})
	if not changes is Dictionary: return {"error": "dials must be an object"}
	var dials: Dictionary = changes
	var error := profile.apply_dials(dials)
	if not error.is_empty(): return {"error": error}
	if robot == null: _seat_computer(seat, profile)
	else: robot.use_profile(profile)
	var result := {"ship": letter, "robot_level": RobotProfile.NAMES[profile.level], "robot_dials": profile.dials()}
	_log.event("robot.profile", result.merged({"source": "agent", "round": 0, "tick": 0}))
	var now := Time.get_ticks_msec()
	if now >= _mark_until: _agent_notice_ships = 0
	_agent_notice_ships |= 1 << seat
	_mark.text = "Agent: dials changed on ships A and B" if _agent_notice_ships == 3 \
		else "Agent: ship %s dials changed" % "AB"[seat]
	_mark_until = now + 2000
	_mark.show()
	if not _is_playing or get_tree().paused: _refresh()
	return result


func _match_status() -> Dictionary:
	var ships: Array[Dictionary] = []
	if _is_playing:
		ships = _duel.ship_pools()
	for i in _pilots.size():
		if not _is_playing:
			ships.append({"ship": "ab"[i], "type": ShipProfile.NAMES[_hulls[i]], "energy": null, "shield": null})
		var pilot := _pilots[i]
		var robot := pilot as ComputerPilot
		ships[i]["pilot"] = "empty" if pilot == null else ("robot" if robot != null else "person")
		ships[i]["copilot"] = _copilots[i].status()
		if robot != null:
			ships[i]["robot_level"] = RobotProfile.NAMES[robot.profile.level]
			ships[i]["robot_dials"] = robot.profile.dials()
	var state := "paused" if get_tree().paused else "playing"
	return {"state": state if _is_playing else "lobby", "score": _score.duplicate(), "ships": ships,
		"map": Field.MAP_NAMES[_active_map()], "round": _match_round, "seconds": _duel.elapsed_seconds() if _is_playing else 0.0}


## Gives the device the selected free seat, or the first open one.
func _seat(device: int, preferred: int) -> void:
	var seat := preferred if preferred >= 0 and _pilots[preferred] == null else _pilots.find(null)
	if seat < 0 or _help.is_editing or _seat_for_device(device) >= 0:
		return
	_fill(seat, Pilot.new(device, _controls))
	if not _is_playing:
		_log_setting(NAMES[seat], "Open", "Player")


func _seat_for_device(device: int) -> int:
	for i in _pilots.size():
		if _pilots[i] != null and _pilots[i].device == device:
			return i
	return -1


func _seat_pad(device: int) -> void:
	var has_seat_or_request := _waiting_pads.has(device)
	var can_wait := null in _pilots
	for pilot in _pilots:
		if pilot != null:
			has_seat_or_request = has_seat_or_request or pilot.device == device
			can_wait = can_wait and not _mirrors(device, pilot.device)
	if has_seat_or_request:
		_drop_mirrored_waits(device)
		return
	if not can_wait:
		return
	for other: int in _waiting_pads:
		if _mirrors(device, other):
			return
	_waiting_pads[device] = -1 if _is_playing else _help.start_seat()


func _drop_mirrored_waits(device: int) -> void:
	for other: int in _waiting_pads.keys():
		if _mirrors(device, other):
			_waiting_pads.erase(other)


func _mirrors(device: int, other: int) -> bool:
	return _pad_press_usec.has(other) \
		and _pad_press_usec[device] - _pad_press_usec[other] <= TWIN_WINDOW_USEC \
		and _opposite_pads(device, other)


func _opposite_pads(device: int, other: int) -> bool:
	return device != other and _is_steam_pad(device) != _is_steam_pad(other)


func _is_steam_pad(device: int) -> bool:
	if device not in Input.get_connected_joypads():
		return false
	return Input.get_joy_info(device).has("steam_input_index") \
		or Input.get_joy_name(device).contains("Steam Virtual")


## A match paused for a missing controller resumes once its seats are filled.
func _fill(seat: int, pilot: Pilot) -> void:
	_pilots[seat] = pilot
	_start_notice = ""
	_log.event("player.joined", {"ship": "ab"[seat], "device": pilot.device})
	if null not in _pilots:
		_waiting_pads.clear()
		if _is_playing:
			_reset_torpedo_inputs()
			get_tree().paused = false
	_refresh()


func _start_match() -> void:
	var open: Array[String] = []
	for i in _pilots.size():
		if _pilots[i] == null:
			open.append(NAMES[i])
	if not open.is_empty():
		_start_notice = "%s %s open" % [" and ".join(open), "is" if open.size() == 1 else "are"]
		_refresh()
		return
	_waiting_pads.clear()
	_start_sticks.clear()
	_controls.hold_menu_axes(Input.get_connected_joypads())
	_is_playing = true
	_next_round()


func _start_story(device: int) -> void:
	_waiting_pads.clear()
	_start_sticks.clear()
	_clear_seats()
	_start_notice = ""
	_is_playing = true
	_pilots[0] = Pilot.new(device, _controls)
	_log.event("player.joined", {"ship": "a", "device": device})
	var shortcut := _help.story_mission == 1
	_campaign = CampaignProgress.new(CampaignProgress.ESCORTS, shortcut, StarChart.GARDEN if shortcut else StarChart.START)
	_open_mission(_campaign.pending_mission())


func _open_mission(index: int) -> void:
	_clear_story()
	var mission := MISSIONS[index].instantiate() as StoryMission
	_story = mission
	mission.fight_requested.connect(_start_story_fight)
	mission.returned.connect(_finish_mission)
	add_child(mission)
	_pilots[1] = _new_robot(1, RobotProfile.new(mission.opponent_level()))
	_replace_duel("story_opening")
	mission.begin(_log, _campaign)
	_refresh()


func _finish_mission() -> void:
	_campaign.finish_mission()
	_clear_story()
	var map_scene := OVERWORLD.instantiate() as Overworld
	_story = map_scene
	map_scene.mission_requested.connect(_open_mission)
	map_scene.backdrop_changed.connect(_story_backdrop)
	add_child(map_scene)
	_replace_duel("overworld")
	map_scene.begin(_log, _campaign)
	_refresh()


func _story_backdrop(layout: Field.Map) -> void:
	_duel.set_map(layout)


func _story_input(event: InputEvent) -> bool:
	var pilot := _pilots[0]
	if pilot == null:
		return false
	var device := pilot.device
	var from_pad := event is InputEventJoypadButton or event is InputEventJoypadMotion
	if (from_pad and event.device != device) or (event is InputEventKey and device >= 0):
		return false
	var direction := _help.start_stick_direction(device) if event is InputEventJoypadMotion else _help.start_direction(event)
	return _story.handle(event, direction)


func _start_story_fight() -> void:
	var enemy := _pilots[1] as ComputerPilot
	var level := (_story as StoryMission).opponent_level()
	if enemy.profile.level != level:
		enemy.use_profile(RobotProfile.new(level))
	_controls.hold_menu_axes(Input.get_connected_joypads())
	_next_round()


func _leave_start_seat(device: int) -> void:
	_waiting_pads.erase(device)
	var seat := _seat_for_device(device)
	if seat >= 0:
		_vacate(seat)
		_log_setting(NAMES[seat], "Player", "Open")
		_refresh()


func _vacate(seat: int) -> void:
	_log.event("player.left", {"ship": "ab"[seat], "device": _pilots[seat].device})
	_pilots[seat] = null
	_start_notice = ""


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if connected:
		var known := device in Input.get_connected_joypads() and Input.is_joy_known(device)
		var model := Input.get_joy_name(device) if known else "Gamepad"
		_pad_names[device] = _log.safe_text(model)
		_log.event("gamepad.connected", {"device": device, "name": _pad_names[device]})
		return
	_log.event("gamepad.lost", {"device": device, "name": _pad_names.get(device, "Gamepad")})
	_help.release_gamepad(device)
	_controls.release_device(device)
	_pad_names.erase(device)
	_pad_press_usec.erase(device)
	_waiting_pads.erase(device)
	_start_sticks.erase(device)
	for control: JoyButton in _menu_pad_device.keys():
		if _menu_pad_device[control] == device:
			_menu_pad_device.erase(control)
			_menu_pad_usec.erase(control)
	var seat := _seat_for_device(device)
	if seat >= 0:
		_vacate(seat)
		if _is_playing and _course_line:
			_duel.set_course_line(true)
		get_tree().paused = _is_playing
	_refresh()


func _clear_story() -> void:
	if _story != null:
		_story.show_captions(false)
		_story.hide()
		_story.queue_free()
		_story = null


func _show_lobby() -> void:
	_clear_story()
	_campaign = null
	_waiting_pads.clear()
	_start_sticks.clear()
	_is_playing = false
	_start_notice = ""
	_help.reset_start()
	_match_round = 0
	_clear_seats()
	_score.assign([0, 0])
	_replace_duel()
	get_tree().paused = false
	_refresh()


func _clear_seats() -> void:
	for i in _pilots.size():
		if _pilots[i] != null:
			_log.event("player.left", {"ship": "ab"[i], "device": _pilots[i].device})
	_pilots = [null, null]  # A new array, because the old round reads its own until the frame ends.


func _mark_shortcuts() -> Dictionary:
	return {"f12": _controls.is_key_free(KEY_F12), "right_stick": _controls.is_free(JOY_BUTTON_RIGHT_STICK)}


func _active_map() -> Field.Map:
	var world := _story as Overworld
	if world != null:
		return world.backdrop()
	return Field.Map.DEEP_SPACE if _story != null else _map


func _replace_duel(reason: String = "lobby") -> void:
	_round_result_text = ""
	if _duel != null:
		_duel.set_physics_process(false)
		_duel.finish(reason)
		_duel.queue_free()
	_duel = DUEL.instantiate()
	var mission := _story as StoryMission
	if mission != null:
		_duel.set_hulls(mission.hulls(), mission.violet_opponent)
	else:
		_duel.set_hulls(_hulls)
	add_child(_duel)
	_duel.set_map(_active_map())
	_duel.set_warning_voices(_warning_voices)
	_duel.set_course_line(_course_line)


func _next_round() -> void:
	_match_round += 1
	_replace_duel("next_round")
	_reset_torpedo_inputs()
	for i in _pilots.size():
		_copilots[i].begin_round()
		var robot := _pilots[i] as ComputerPilot
		if robot != null:
			_pilots[i] = _new_robot(i, robot.profile)
	_duel.decided.connect(_on_decided)
	_duel.begin(_pilots, _log, randi(), _copilots)
	_refresh()


func _reset_torpedo_inputs() -> void:
	for pilot in _pilots:
		if pilot != null and pilot.device != Pilot.COMPUTER:
			pilot.reset_torpedo_input()


func _on_decided(winner: int) -> void:
	if winner >= 0 and _story == null:
		_score[winner] += 1
	_round_report = _match_status()
	var ships: Array[Dictionary] = _round_report["ships"]
	_round_report["winner"] = _duel.add_verdict(ships)
	_round_result_text = "Both ships lost" if winner < 0 else "%s wins the round" % NAMES[winner]
	var timed_out := _duel.timed_out()
	if timed_out:
		_round_result_text = "Draw: time limit"
	_refresh()
	var finished := _duel
	await get_tree().create_timer(NEXT_ROUND_DELAY, false).timeout
	if finished != _duel or not _is_playing:
		return
	var mission := _story as StoryMission
	if mission != null:
		_replace_duel("story_ending")
		mission.conclude(winner, timed_out)
		_refresh()
	else:
		_next_round()


func _refresh() -> void:
	for seat in _copilots.size():
		if not _copilot_eligible(seat):
			_clear_copilot(seat)
	if _is_playing:
		_duel.refresh_copilots()
	var paused := get_tree().paused
	if _story != null:
		_story.show_captions(not paused and not _help.is_editing)
		if paused:
			_story.release_input()
	_title.visible = not _is_playing
	_help.visible = _help.is_editing or not _is_playing
	_message.visible = not _help.is_editing
	_help.show_state(_pilots, _is_playing, get_window().mode == Window.MODE_FULLSCREEN, _warning_voices, _course_line)
	_score_label.visible = _is_playing and _story == null
	_score_label.text = "%d  –  %d" % _score
	_message.text = _round_result_text if _is_playing else _start_notice
	if paused:
		var lines: Array[String] = ["Paused"]
		var invitation := "press A  (keyboard: %s or %s)" % [
			_controls.label(Controls.Column.LEFT_KEYS, Controls.Action.TORPEDO),
			_controls.label(Controls.Column.RIGHT_KEYS, Controls.Action.TORPEDO)]
		for i in _pilots.size():
			var level := _help.robot_level(i)
			if _pilots[i] is ComputerPilot:
				lines.append("%s: computer, %s" % [NAMES[i], level])
			else:
				var seat := invitation if _pilots[i] == null else "ready"
				lines.append("%s: %s  (robot: %s)" % [NAMES[i], seat, level])
		lines.append("Back or Tab: Options")
		if null in _pilots:
			if _story == null:
				lines.append("Y: add computer  (F3 or F4)")
		else:
			lines.append("Start, Esc or P: continue")
		_message.text = "\n".join(lines)


func _toggle_fullscreen() -> void:
	var window := get_window()
	var before := window.mode == Window.MODE_FULLSCREEN
	window.mode = Window.MODE_WINDOWED if before else Window.MODE_FULLSCREEN
	_log_setting("Full screen", before, window.mode == Window.MODE_FULLSCREEN)
	_refresh()
