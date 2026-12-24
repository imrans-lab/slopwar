class_name ControlsPanel
extends PanelContainer
## Shows the controls, and lets players change them with a gamepad or the keyboard.

const ROWS: Array[String] = ["Turn left", "Turn right", "Thrust", "Missile", "Beam", "Hyperspace",
	"Energy to shield", "Shield to energy"]
const COLUMNS := 3
const HEADING := "[cell padding=14,1,14,1][color=#ffc27a]%s[/color][/cell]"
const CELL := "[cell padding=14,1,14,1]%s[/cell]"
const CHOSEN_CELL := "[cell padding=14,1,14,1 bg=#7a4a18]%s[/cell]"
const STICK_REST := 0.3

var is_editing := false
var _controls: Controls
var _row := 0
var _column := Controls.Column.GAMEPAD
var _is_waiting := false  ## For the new control to be pressed.
var _pushed_axes: Array[int] = []  ## Sticks and triggers that must be let go before they count.

@onready var _text: RichTextLabel = $Controls


func setup(controls: Controls) -> void:
	_controls = controls
	_refresh()


func open(from_gamepad: bool) -> void:
	is_editing = true
	_is_waiting = false
	_column = Controls.Column.GAMEPAD if from_gamepad else Controls.Column.LEFT_KEYS
	_refresh()


## Takes every event while editing.
func handle(event: InputEvent) -> void:
	if _is_resting(event):
		return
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
	var stick := Vector2.ZERO
	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		if motion.axis == JOY_AXIS_LEFT_Y:
			stick.y = motion.axis_value
	if _is_key(event, KEY_ESCAPE) or _is_key(event, KEY_TAB) or _is_button(event, JOY_BUTTON_B) \
			or _is_button(event, JOY_BUTTON_START):
		is_editing = false
	elif _is_key(event, KEY_UP) or _is_button(event, JOY_BUTTON_DPAD_UP) or stick.y < 0.0:
		_row = posmod(_row - 1, ROWS.size())
	elif _is_key(event, KEY_DOWN) or _is_button(event, JOY_BUTTON_DPAD_DOWN) or stick.y > 0.0:
		_row = posmod(_row + 1, ROWS.size())
	elif _is_key(event, KEY_LEFT):
		_column = posmod(_column - 1, COLUMNS) as Controls.Column
	elif _is_key(event, KEY_RIGHT):
		_column = posmod(_column + 1, COLUMNS) as Controls.Column
	elif _is_key(event, KEY_ENTER) or _is_button(event, JOY_BUTTON_A):
		_is_waiting = true
	elif _is_key(event, KEY_DELETE) or _is_button(event, JOY_BUTTON_X):
		_controls.reset()
	if event is InputEventJoypadButton or stick != Vector2.ZERO:
		_column = Controls.Column.GAMEPAD


func _is_key(event: InputEvent, key: Key) -> bool:
	return event is InputEventKey and (event as InputEventKey).physical_keycode == key


func _is_button(event: InputEvent, button: JoyButton) -> bool:
	return event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == button


func _refresh() -> void:
	var cells := HEADING % "" + HEADING % "Gamepad" + HEADING % "Keyboard, left" + HEADING % "Keyboard, right"
	for row in ROWS.size():
		cells += HEADING % ROWS[row]
		for column in COLUMNS:
			var is_chosen := is_editing and row == _row and column == _column
			var words := _controls.label(column as Controls.Column, row as Controls.Action)
			cells += (CHOSEN_CELL if is_chosen else CELL) % ("press it now" if is_chosen and _is_waiting else words)
	cells += HEADING % "Computer player" + CELL % "Y" + CELL % "F3: ship A" + CELL % "F4: ship B"
	cells += HEADING % "Pause" + CELL % "Start" + CELL % "Esc" + CELL % ""
	var hint := "Left bumper or Tab: change controls      F11: full screen"
	if is_editing and _is_waiting:
		hint = "Press the new control      Start or Esc: cancel"
	elif is_editing:
		hint = "D-pad or arrows: choose      A or Enter: change      X or Delete: reset all      B or Esc: done"
	_text.text = "[table=4]%s[/table]\n[center]%s[/center]" % [cells, hint]
