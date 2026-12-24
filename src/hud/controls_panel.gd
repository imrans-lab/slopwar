class_name ControlsPanel
extends PanelContainer
## Lets players change robot levels and controls with a gamepad or keyboard.

signal level_changed(seat: int, level: RobotProfile.Level)
signal agent_access_changed(enabled: bool)

const ROWS: Array[String] = ["Turn left", "Turn right", "Thrust", "Missile", "Beam", "Hyperspace",
	"Energy to shield", "Shield to energy"]
const COLUMNS := 3
const HEADING := "[cell padding=14,1,14,1][color=#ffc27a]%s[/color][/cell]"
const CELL := "[cell padding=14,1,14,1]%s[/cell]"
const CHOSEN_CELL := "[cell padding=14,1,14,1 bg=#7a4a18]%s[/cell]"
const STICK_REST := 0.3

var is_editing := false
var _controls: Controls
var _levels: Array[RobotProfile.Level]
var _pilots: Array[Pilot] = []
var _desktop := false
var _agent_enabled := false
var _agent_status := "Off"
var _agent_saved := true
var _row := 0
var _column := Controls.Column.GAMEPAD
var _gamepad := -1
var _is_waiting := false  ## For the new control to be pressed.
var _pushed_axes: Array[int] = []  ## Sticks and triggers that must be let go before they count.

@onready var _text: RichTextLabel = $Controls


func setup(controls: Controls, levels: Array[RobotProfile.Level], desktop: bool) -> void:
	_controls = controls
	_levels = levels
	_desktop = desktop
	_row = -_levels.size()
	_refresh()


func show_agent_access(enabled: bool, status: String) -> void:
	_agent_enabled = enabled
	_agent_status = status
	_refresh()


func show_pilots(pilots: Array[Pilot]) -> void:
	_pilots = pilots
	_refresh()


func _robot(seat: int) -> ComputerPilot:
	return _pilots[seat] as ComputerPilot if seat < _pilots.size() else null


func show_agent_save_status(saved: bool) -> void:
	if _agent_saved != saved:
		_agent_saved = saved
		_refresh()


func open(gamepad: int) -> void:
	is_editing = true
	_is_waiting = false
	_gamepad = gamepad
	_pushed_axes.clear()
	_column = Controls.Column.GAMEPAD if gamepad >= 0 else Controls.Column.LEFT_KEYS
	_refresh()


func release_gamepad(device: int) -> void:
	if _gamepad == device:
		_gamepad = -1
		_pushed_axes.clear()


## Takes every event while editing.
func handle(event: InputEvent) -> void:
	var from_gamepad := event is InputEventJoypadButton or event is InputEventJoypadMotion
	if from_gamepad and _gamepad >= 0 and event.device != _gamepad:
		return
	if _is_resting(event):
		return
	if from_gamepad and _gamepad < 0:
		_gamepad = event.device
	if _is_waiting:
		_take(event)
	else:
		_navigate(event)
	_refresh()


## Tracks sticks and triggers, so that one push counts once. True when the event means nothing new.
func _is_resting(event: InputEvent) -> bool:
	if event is not InputEventJoypadMotion:
		return not event.is_pressed()
	var motion := event as InputEventJoypadMotion
	var is_pushed := absf(motion.axis_value) > Controls.FIRM_PRESS
	if absf(motion.axis_value) < STICK_REST:
		_pushed_axes.erase(motion.axis)
	if not is_pushed or motion.axis in _pushed_axes:
		return true
	_pushed_axes.append(motion.axis)
	return false


func _take(event: InputEvent) -> void:
	if _is_key(event, KEY_ESCAPE) or _is_button(event, JOY_BUTTON_START):
		_is_waiting = false
		return
	var code := Controls.pad_code(event) if _column == Controls.Column.GAMEPAD else Controls.key_code(event)
	if code != Controls.NOTHING:
		_controls.assign(_column, _row as Controls.Action, code)
		_is_waiting = false


func _navigate(event: InputEvent) -> void:
	if _row < 0 and event.is_echo():
		return
	var stick := Vector2.ZERO
	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		if motion.axis == JOY_AXIS_LEFT_X:
			stick.x = motion.axis_value
		elif motion.axis == JOY_AXIS_LEFT_Y:
			stick.y = motion.axis_value
	var first := -_levels.size() - int(_desktop)
	var confirm := _is_key(event, KEY_ENTER) or _is_button(event, JOY_BUTTON_A)
	if _is_key(event, KEY_ESCAPE) or _is_key(event, KEY_TAB) or _is_button(event, JOY_BUTTON_B) \
			or _is_button(event, JOY_BUTTON_START):
		is_editing = false
	elif _is_key(event, KEY_UP) or _is_button(event, JOY_BUTTON_DPAD_UP) or stick.y < 0.0:
		_row = posmod(_row - first - 1, ROWS.size() - first) + first
	elif _is_key(event, KEY_DOWN) or _is_button(event, JOY_BUTTON_DPAD_DOWN) or stick.y > 0.0:
		_row = posmod(_row - first + 1, ROWS.size() - first) + first
	elif _is_key(event, KEY_DELETE) or _is_button(event, JOY_BUTTON_X):
		_controls.reset()
	elif _row < 0:
		var left := _is_key(event, KEY_LEFT) or _is_button(event, JOY_BUTTON_DPAD_LEFT) or stick.x < 0.0
		var right := _is_key(event, KEY_RIGHT) or _is_button(event, JOY_BUTTON_DPAD_RIGHT) or stick.x > 0.0
		if left or right or confirm:
			if _desktop and _row == first:
				agent_access_changed.emit(not _agent_enabled)
			else:
				var seat := _row + _levels.size()
				var robot := _robot(seat)
				var selected := robot.profile.level if robot != null else _levels[seat]
				var level := posmod(selected + (-1 if left else 1), RobotProfile.NAMES.size())
				level_changed.emit(seat, level as RobotProfile.Level)
	elif _is_key(event, KEY_LEFT):
		_column = posmod(_column - 1, COLUMNS) as Controls.Column
	elif _is_key(event, KEY_RIGHT):
		_column = posmod(_column + 1, COLUMNS) as Controls.Column
	elif confirm:
		_is_waiting = true
	if event is InputEventJoypadButton or stick.y != 0.0:
		_column = Controls.Column.GAMEPAD


func _is_key(event: InputEvent, key: Key) -> bool:
	return event is InputEventKey and (event as InputEventKey).physical_keycode == key


func _is_button(event: InputEvent, button: JoyButton) -> bool:
	return event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == button


func _refresh() -> void:
	var robot_rows := ""
	if _desktop:
		var chosen := is_editing and _row == -_levels.size() - 1
		var status := _agent_status if _agent_saved else _agent_status + ", not saved"
		robot_rows += HEADING % "Agent access"
		robot_rows += (CHOSEN_CELL if chosen else CELL) % ("< %s >" % status)
	for i in _levels.size():
		var robot := _robot(i)
		var level := robot.profile.label() if robot != null else RobotProfile.NAMES[_levels[i]]
		var chosen := is_editing and _row == i - _levels.size()
		robot_rows += HEADING % ("Ship %s robot" % "AB"[i])
		robot_rows += (CHOSEN_CELL if chosen else CELL) % ("< %s >" % level)
	var cells := HEADING % "" + HEADING % "Gamepad" + HEADING % "Keyboard, left" + HEADING % "Keyboard, right"
	for row in ROWS.size():
		cells += HEADING % ROWS[row]
		for column in COLUMNS:
			var is_chosen := is_editing and row == _row and column == _column
			var words := _controls.label(column as Controls.Column, row as Controls.Action)
			cells += (CHOSEN_CELL if is_chosen else CELL) % ("press it now" if is_chosen and _is_waiting else words)
	cells += HEADING % "Computer player" + CELL % "Y" + CELL % "F3: ship A" + CELL % "F4: ship B"
	cells += HEADING % "Pause" + CELL % "Start" + CELL % "Esc" + CELL % ""
	var hint := "Left bumper or Tab: settings      F11: full screen"
	if is_editing and _is_waiting:
		hint = "Press the new control      Start or Esc: cancel"
	elif is_editing:
		hint = "D-pad or arrows: choose      A or Enter: change\nX or Delete: reset controls      B or Esc: done"
	_text.text = "[center]Settings\n[table=2]%s[/table][/center]\n[table=4]%s[/table]\n[center]%s[/center]" % [robot_rows, cells, hint]
