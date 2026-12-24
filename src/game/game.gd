class_name Game
extends Node
## Runs the match: seats two players, plays round after round, keeps score, pauses.

const DUEL := preload("res://src/game/duel.tscn")
const NAMES: Array[String] = ["Ship A", "Ship B"]
const NEXT_ROUND_DELAY := 2.5
const TWIN_WINDOW_MS := 80

var _pilots: Array[Pilot] = [null, null]
var _controls := Controls.new()
var _score: Array[int] = [0, 0]
var _duel: Duel
var _is_playing := false
var _last_seat_ms := -1000
var _last_seat_device := Pilot.NO_DEVICE
var _ignored_twins: Dictionary[int, int] = {}

@onready var _title: Label = $HUD/Title
@onready var _message: Label = $HUD/Message
@onready var _help: ControlsPanel = $HUD/Help
@onready var _score_label: Label = $HUD/Score


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_controls.load_saved()
	_help.setup(_controls)
	_show_lobby()


func _input(event: InputEvent) -> void:
	if _help.is_editing:
		_help.handle(event)
		if not _help.is_editing:
			_refresh()
		return
	var device := Pilot.joining_device(event, _controls)
	if device != Pilot.NO_DEVICE and null in _pilots:
		_seat(device)
	elif _is_press(event, [KEY_F3], []):
		_seat_computer(0)
	elif _is_press(event, [KEY_F4], []):
		_seat_computer(1)
	elif _is_press(event, [], [JOY_BUTTON_Y]):
		_seat_computer(_pilots.find(null))
	elif _help.visible and _is_press(event, [KEY_TAB], [JOY_BUTTON_LEFT_SHOULDER]):
		_help.open(event is InputEventJoypadButton)
	elif _is_press(event, [KEY_F11], []):
		_toggle_fullscreen()
	elif _is_press(event, [KEY_ESCAPE, KEY_P], [JOY_BUTTON_START]):
		if not _is_playing:
			if (event is InputEventKey) and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
				get_tree().quit()
		elif null not in _pilots:
			get_tree().paused = not get_tree().paused
			_refresh()
	elif _is_press(event, [KEY_BACKSPACE], [JOY_BUTTON_BACK]):
		if get_tree().paused:
			_show_lobby()
		elif not _is_playing:
			_pilots.assign([null, null])
			_refresh()


func _is_press(event: InputEvent, keys: Array[Key], buttons: Array[JoyButton]) -> bool:
	if not event.is_pressed() or event.is_echo():
		return false
	if event is InputEventKey:
		return (event as InputEventKey).physical_keycode in keys
	return event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index in buttons


## Lets the computer play the ship, if nobody has it yet.
func _seat_computer(seat: int) -> void:
	if seat >= 0 and _pilots[seat] == null:
		_fill(seat, ComputerPilot.new())


## Gives the device the first free seat.
func _seat(device: int) -> void:
	if _ignored_twins.has(device):
		return
	for pilot in _pilots:
		if pilot != null and pilot.device == device:
			return
	# Steam can show one controller twice, as itself and as a Steam pad. Both report the same
	# press at the same moment. Keep the first until one of the devices disconnects.
	if device >= 0:
		var now := Time.get_ticks_msec()
		if _last_seat_device >= 0 and now - _last_seat_ms < TWIN_WINDOW_MS \
				and _is_steam_pad(device) != _is_steam_pad(_last_seat_device):
			_ignored_twins[device] = _last_seat_device
			return
		_last_seat_ms = now
		_last_seat_device = device
	_fill(_pilots.find(null), Pilot.new(device, _controls))


func _is_steam_pad(device: int) -> bool:
	return Input.get_joy_info(device).has("steam_input_index") \
		or Input.get_joy_name(device).contains("Steam Virtual")


## The match starts, or goes on, when both seats are taken.
func _fill(seat: int, pilot: Pilot) -> void:
	_pilots[seat] = pilot
	if _is_playing:
		_duel.pilot_joined(seat)
	if null not in _pilots:
		get_tree().paused = false
		if not _is_playing:
			_is_playing = true
			_next_round()
	_refresh()


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if connected:
		return
	if device == _last_seat_device:
		_last_seat_device = Pilot.NO_DEVICE
	for twin: int in _ignored_twins.keys():
		if twin == device or _ignored_twins[twin] == device:
			_ignored_twins.erase(twin)
	for i in _pilots.size():
		if _pilots[i] != null and _pilots[i].device == device:
			_pilots[i] = null
			get_tree().paused = _is_playing
	_refresh()


func _show_lobby() -> void:
	_is_playing = false
	_pilots = [null, null]  # A new array, because the old round reads its own until the frame ends.
	_score.assign([0, 0])
	_replace_duel()
	get_tree().paused = false
	_refresh()


func _replace_duel() -> void:
	if _duel != null:
		_duel.set_physics_process(false)
		_duel.queue_free()
	_duel = DUEL.instantiate()
	add_child(_duel)


func _next_round() -> void:
	_replace_duel()
	_duel.decided.connect(_on_decided)
	_duel.begin(_pilots)
	_refresh()


func _on_decided(winner: int) -> void:
	if winner >= 0:
		_score[winner] += 1
	_refresh()
	_message.text = "Both ships lost" if winner < 0 else "%s wins the round" % NAMES[winner]
	var finished := _duel
	await get_tree().create_timer(NEXT_ROUND_DELAY, false).timeout
	if finished == _duel and _is_playing:  # Nobody left the match meanwhile.
		_next_round()


func _refresh() -> void:
	var paused := get_tree().paused
	_title.visible = not _is_playing
	_help.visible = not _is_playing or paused
	_score_label.visible = _is_playing
	_score_label.text = "%d  –  %d" % _score
	_message.text = ""
	if null in _pilots:
		var lines: Array[String] = []
		var invitation := "press A  (keyboard: %s or %s)" % [
			_controls.label(Controls.Column.LEFT_KEYS, Controls.Action.MISSILE),
			_controls.label(Controls.Column.RIGHT_KEYS, Controls.Action.MISSILE)]
		for i in _pilots.size():
			lines.append("%s:  %s" % [NAMES[i], invitation if _pilots[i] == null else "ready"])
		_message.text = "\n".join(lines)
	elif paused:
		_message.text = "Paused\nStart or Esc: continue     Back or Backspace: end the match"


func _toggle_fullscreen() -> void:
	var window := get_window()
	window.mode = Window.MODE_WINDOWED if window.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
