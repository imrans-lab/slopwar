class_name Game
extends Node
## Runs the match: seats two players, plays round after round, keeps score, pauses.

const DUEL := preload("res://src/game/duel.tscn")
const NAMES: Array[String] = ["Ship A", "Ship B"]
const SETTINGS_FILE := "user://settings.cfg"
const AGENT_SERVER := "res://src/mcp/mcp_http.gd"
const NEXT_ROUND_DELAY := 2.5
const TWIN_WINDOW_USEC := 80_000

var _pilots: Array[Pilot] = [null, null]
var _controls := Controls.new()
var _settings := ConfigFile.new()
var _warning_voices := true
var _robot_levels: Array[RobotProfile.Level] = [RobotProfile.Level.NORMAL, RobotProfile.Level.NORMAL]
var _score: Array[int] = [0, 0]
var _match_round := 0
var _round_result_text := ""
var _log := SessionLog.new()
var _duel: Duel
var _is_playing := false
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
	var screen := Vector2i.ZERO if DisplayServer.get_name() == "headless" else DisplayServer.screen_get_size()
	_log.event("session.start", {"version": ProjectSettings.get_setting("application/config/version", ""),
		"godot": Engine.get_version_info()["string"], "system": OS.get_name(),
		"gpu": RenderingServer.get_video_adapter_name(), "screen": [screen.x, screen.y],
		"mark": _mark_shortcuts(), "order_fields": SessionLog.ORDER_FIELDS})
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	for device in Input.get_connected_joypads():
		_on_joy_connection_changed(device, true)
	_controls.changed.connect(func(bindings: Array[PackedInt32Array]) -> void:
		_log.event("controls.changed", {"mark": _mark_shortcuts(), "bindings": bindings}))
	var desktop := OS.has_feature("pc") and not OS.has_feature("web")
	_help.setup(_controls, _robot_levels, desktop, not OS.has_feature("web") and not OS.has_feature("ios"))
	_help.level_changed.connect(_set_robot_level)
	_help.warning_voices_changed.connect(_set_warning_voices)
	_help.closed.connect(_close_options)
	_help.fullscreen_requested.connect(_toggle_fullscreen)
	_help.end_requested.connect(_end_from_options)
	_help.quit_requested.connect(get_tree().quit)
	if desktop:
		_help.agent_access_changed.connect(_set_agent_access)
		if _settings.get_value("agent", "enabled", false) == true:
			_apply_agent_access(true)
	_show_lobby()


func _exit_tree() -> void:
	_stop_agent()
	if is_instance_valid(_duel):
		_duel.finish("quit")
	_log.stop()


func _input(event: InputEvent) -> void:
	if _controls.was_menu_press(event):
		get_viewport().set_input_as_handled()
		return
	if _menu_pad_echo(event):
		_controls.hold_menu_press(event)
		get_viewport().set_input_as_handled()
		return
	if _help.is_editing:
		_controls.hold_menu_press(event)
		_help.handle(event)
		get_viewport().set_input_as_handled()
		return
	if _is_press(event, [KEY_TAB], [JOY_BUTTON_BACK]):
		_controls.hold_menu_press(event)
		_open_options(event.device if event is InputEventJoypadButton else -1)
		get_viewport().set_input_as_handled()
		return
	if _is_press(event, [KEY_ESCAPE, KEY_P], [JOY_BUTTON_START]):
		_controls.hold_menu_press(event)
		if _is_playing and null not in _pilots:
			get_tree().paused = not get_tree().paused
			_refresh()
		get_viewport().set_input_as_handled()
		return
	var device := Pilot.joining_device(event, _controls)
	if device >= 0:
		_pad_press_usec[device] = Time.get_ticks_usec()
		_seat_pad(device)
	elif device != Pilot.NO_DEVICE:
		_seat(device)
	elif _is_press(event, [KEY_F3], []):
		_seat_computer(0)
	elif _is_press(event, [KEY_F4], []):
		_seat_computer(1)
	elif _is_press(event, [], [JOY_BUTTON_Y]):
		_seat_computer(_pilots.find(null))
	elif OS.has_feature("pc") and _is_press(event, [KEY_F11], []):
		_toggle_fullscreen()
	elif (_controls.is_key_free(KEY_F12) and _is_press(event, [KEY_F12], [])) \
			or (_controls.is_free(JOY_BUTTON_RIGHT_STICK) and _is_press(event, [], [JOY_BUTTON_RIGHT_STICK])):
		_log.flush_orders()
		if _log.event("mark"):
			_agent_notice_ships = 0
			_mark.text = "Marked"
			_mark_until = Time.get_ticks_msec() + 850
			_mark.show()


## Steam may deliver one press from both a virtual and a physical controller.
func _menu_pad_echo(event: InputEvent) -> bool:
	if event is not InputEventJoypadButton or not event.is_pressed():
		return false
	var button := (event as InputEventJoypadButton).button_index
	var now := Time.get_ticks_usec()
	var other := _menu_pad_device[button] if _menu_pad_device.has(button) else Pilot.NO_DEVICE
	if other >= 0 and now - _menu_pad_usec[button] <= TWIN_WINDOW_USEC and _opposite_pads(event.device, other):
		return true
	var accepted := _help.accepts_pad(event.device) if _help.is_editing else button in [JOY_BUTTON_START, JOY_BUTTON_BACK]
	if accepted:
		_menu_pad_device[button] = event.device
		_menu_pad_usec[button] = now
	return false


func _open_options(device: int) -> void:
	_waiting_pads.clear()
	_options_paused_round = _is_playing and not get_tree().paused
	if _is_playing:
		get_tree().paused = true
	_help.open(device)
	_refresh()


func _close_options(resume: bool) -> void:
	_hide_options()
	if (resume or _options_paused_round) and _is_playing and null not in _pilots:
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
	if _frame_at != 0 and _is_playing and not get_tree().paused:
		_log.note_frame(frame_at - _frame_at)
	_frame_at = frame_at
	if _mark.visible and Time.get_ticks_msec() >= _mark_until:
		_mark.hide()
	if _waiting_pads.is_empty():
		return
	var now := Time.get_ticks_usec()
	for device: int in _waiting_pads.keys():
		if now - _waiting_pads[device] > TWIN_WINDOW_USEC:
			_waiting_pads.erase(device)
			_seat(device)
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


func _set_robot_level(seat: int, level: RobotProfile.Level) -> void:
	_robot_levels[seat] = level
	var name_of_level := RobotProfile.NAMES[level]
	var robot := _pilots[seat] as ComputerPilot
	if robot != null:
		robot.use_profile(RobotProfile.new(level))
		if _is_playing:
			_log.event("robot.profile", {"ship": "ab"[seat], "robot_level": name_of_level,
				"robot_dials": robot.profile.dials()})
	_settings.set_value("robots", "ab"[seat], name_of_level)
	_save_settings()
	_refresh()


func _save_settings() -> Error:
	var result := _settings.save(SETTINGS_FILE)
	if result != OK:
		push_warning("Could not save settings: " + error_string(result))
	else:
		_help.show_agent_save_status(true)
	return result


func _set_agent_access(enabled: bool) -> void:
	_apply_agent_access(enabled)
	_settings.set_value("agent", "enabled", enabled)
	_help.show_agent_save_status(_save_settings() == OK)
	_refresh()


func _set_warning_voices(enabled: bool) -> void:
	_warning_voices = enabled
	_duel.set_warning_voices(enabled)
	_settings.set_value("audio", "warning_voices", enabled)
	_save_settings()
	_refresh()


func _apply_agent_access(enabled: bool) -> void:
	_stop_agent()
	var status := "Off"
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
		else:
			status = "Port unavailable"
			_agent = null
			_log.event("agent.listen_failed", {"reason": error_string(result)})
	_help.show_agent_access(enabled, status)


func _stop_agent() -> void:
	if _agent != null:
		get_tree().process_frame.disconnect(Callable(_agent, "poll"))
		_agent.call("stop")
		_agent = null


func _log_agent_request(method: String, status: int, reason: String) -> void:
	_log.event("agent.request", {"method": method, "status": status, "reason": reason})


func _agent_tool(tool: String, arguments: Dictionary) -> Dictionary:
	match tool:
		"match_status": return _match_status()
		"set_robot": return _set_agent_robot(arguments)
		"round_result": return _round_report
		"round_reported":
			if is_same(_round_report, arguments): _round_report = {}
	return {}


func _set_agent_robot(arguments: Dictionary) -> Dictionary:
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
			ships.append({"ship": "ab"[i], "energy": null, "shield": null})
		var pilot := _pilots[i]
		var robot := pilot as ComputerPilot
		ships[i]["pilot"] = "empty" if pilot == null else ("robot" if robot != null else "person")
		if robot != null:
			ships[i]["robot_level"] = RobotProfile.NAMES[robot.profile.level]
			ships[i]["robot_dials"] = robot.profile.dials()
	var state := "paused" if get_tree().paused else "playing"
	return {"state": state if _is_playing else "lobby", "score": _score.duplicate(), "ships": ships,
		"round": _match_round, "seconds": _duel.elapsed_seconds() if _is_playing else 0.0}


## Gives the device the first free seat.
func _seat(device: int) -> void:
	var seat := _pilots.find(null)
	if seat < 0 or _help.is_editing:
		return
	for pilot in _pilots:
		if pilot != null and pilot.device == device:
			return
	_fill(seat, Pilot.new(device, _controls))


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
	_waiting_pads[device] = _pad_press_usec[device]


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


## The match starts, or goes on, when both seats are taken.
func _fill(seat: int, pilot: Pilot) -> void:
	_pilots[seat] = pilot
	_log.event("player.joined", {"ship": "ab"[seat], "device": pilot.device})
	if null not in _pilots:
		_waiting_pads.clear()
		get_tree().paused = false
		if not _is_playing:
			_is_playing = true
			_next_round()
	_refresh()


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
	for i in _pilots.size():
		if _pilots[i] != null and _pilots[i].device == device:
			_log.event("player.left", {"ship": "ab"[i], "device": device})
			_pilots[i] = null
			get_tree().paused = _is_playing
	_refresh()


func _show_lobby() -> void:
	_waiting_pads.clear()
	_is_playing = false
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


func _replace_duel(reason: String = "lobby") -> void:
	_round_result_text = ""
	if _duel != null:
		_duel.set_physics_process(false)
		_duel.finish(reason)
		_duel.queue_free()
	_duel = DUEL.instantiate()
	add_child(_duel)
	_duel.set_warning_voices(_warning_voices)


func _next_round() -> void:
	_match_round += 1
	_replace_duel("next_round")
	for i in _pilots.size():
		var robot := _pilots[i] as ComputerPilot
		if robot != null:
			_pilots[i] = _new_robot(i, robot.profile)
	_duel.decided.connect(_on_decided)
	_duel.begin(_pilots, _log, randi())
	_refresh()


func _on_decided(winner: int) -> void:
	if winner >= 0:
		_score[winner] += 1
	_round_report = _match_status()
	var ships: Array[Dictionary] = _round_report["ships"]
	_round_report["winner"] = _duel.add_verdict(ships)
	_round_result_text = "Both ships lost" if winner < 0 else "%s wins the round" % NAMES[winner]
	_refresh()
	var finished := _duel
	await get_tree().create_timer(NEXT_ROUND_DELAY, false).timeout
	if finished == _duel and _is_playing:  # Nobody left the match meanwhile.
		_next_round()


func _refresh() -> void:
	var paused := get_tree().paused
	_title.visible = not _is_playing
	_help.visible = _help.is_editing
	_message.visible = not _help.is_editing
	_help.show_state(_pilots, _is_playing, get_window().mode == Window.MODE_FULLSCREEN, _warning_voices)
	_score_label.visible = _is_playing
	_score_label.text = "%d  –  %d" % _score
	_message.text = _round_result_text
	if not _is_playing or paused:
		var lines: Array[String] = []
		if paused:
			lines.append("Paused")
		var invitation := "press A  (keyboard: %s or %s)" % [
			_controls.label(Controls.Column.LEFT_KEYS, Controls.Action.MISSILE),
			_controls.label(Controls.Column.RIGHT_KEYS, Controls.Action.MISSILE)]
		for i in _pilots.size():
			var level := _help.robot_level(i)
			if _pilots[i] is ComputerPilot:
				lines.append("%s: computer, %s" % [NAMES[i], level])
			else:
				var seat := invitation if _pilots[i] == null else "ready"
				lines.append("%s: %s  (robot: %s)" % [NAMES[i], seat, level])
		lines.append("Back or Tab: Options")
		if null in _pilots:
			lines.append("Y: add computer  (F3 or F4)")
		elif paused:
			lines.append("Start, Esc or P: continue")
		_message.text = "\n".join(lines)
	if not _is_playing and _agent != null:
		_message.text += "\nAgent access: " + str(_agent.call("address"))


func _toggle_fullscreen() -> void:
	var window := get_window()
	window.mode = Window.MODE_WINDOWED if window.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
	_refresh()
