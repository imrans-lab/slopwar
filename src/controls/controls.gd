class_name Controls
extends RefCounted
## Which button, stick, trigger or key does what. Players can change it, and it is saved.
## The keyboard defaults are the keys of the 1985 Spacewar.

enum Action { TURN_LEFT, TURN_RIGHT, THRUST, MISSILE, BEAM, HYPERSPACE, TO_SHIELD, TO_ENERGY }
enum Column { GAMEPAD, LEFT_KEYS, RIGHT_KEYS }

const FILE := "user://controls.cfg"
const NOTHING := -1
## A gamepad code is a button number, or AXIS + 2 * axis, plus 1 for the positive direction.
const AXIS := 1000
const STICK_DEAD_ZONE := 0.25
const FIRM_PRESS := 0.6  ## How far a stick or trigger must move to be chosen.
const FIXED_BUTTONS: Array[JoyButton] = [JOY_BUTTON_START, JOY_BUTTON_BACK, JOY_BUTTON_GUIDE]
const FIXED_KEYS: Array[Key] = [KEY_ESCAPE, KEY_P, KEY_TAB, KEY_ENTER, KEY_KP_ENTER, KEY_BACKSPACE, KEY_F3, KEY_F4, KEY_F11]
const BUTTON_NAMES: Dictionary[int, String] = {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_LEFT_SHOULDER: "Left bumper", JOY_BUTTON_RIGHT_SHOULDER: "Right bumper",
	JOY_BUTTON_LEFT_STICK: "Left stick click", JOY_BUTTON_RIGHT_STICK: "Right stick click",
	JOY_BUTTON_DPAD_UP: "D-pad up", JOY_BUTTON_DPAD_DOWN: "D-pad down",
	JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right",
	AXIS + 2 * JOY_AXIS_LEFT_X: "Left stick left", AXIS + 2 * JOY_AXIS_LEFT_X + 1: "Left stick right",
	AXIS + 2 * JOY_AXIS_LEFT_Y: "Left stick up", AXIS + 2 * JOY_AXIS_LEFT_Y + 1: "Left stick down",
	AXIS + 2 * JOY_AXIS_RIGHT_X: "Right stick left", AXIS + 2 * JOY_AXIS_RIGHT_X + 1: "Right stick right",
	AXIS + 2 * JOY_AXIS_RIGHT_Y: "Right stick up", AXIS + 2 * JOY_AXIS_RIGHT_Y + 1: "Right stick down",
	AXIS + 2 * JOY_AXIS_TRIGGER_LEFT + 1: "Left trigger", AXIS + 2 * JOY_AXIS_TRIGGER_RIGHT + 1: "Right trigger",
}

var _codes: Array[PackedInt32Array] = _defaults()


static func _defaults() -> Array[PackedInt32Array]:
	return [
		PackedInt32Array([AXIS + 2 * JOY_AXIS_LEFT_X, AXIS + 2 * JOY_AXIS_LEFT_X + 1, JOY_BUTTON_A,
			AXIS + 2 * JOY_AXIS_TRIGGER_RIGHT + 1, AXIS + 2 * JOY_AXIS_TRIGGER_LEFT + 1, JOY_BUTTON_B,
			JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]),
		PackedInt32Array([KEY_A, KEY_D, KEY_S, KEY_E, KEY_Q, KEY_X, KEY_C, KEY_Z]),
		PackedInt32Array([KEY_KP_4, KEY_KP_6, KEY_KP_5, KEY_KP_9, KEY_KP_7, KEY_KP_2, KEY_KP_3, KEY_KP_1]),
	]


func code(column: Column, action: Action) -> int:
	return _codes[column][action]


## Gives the action a new control. If something else used it, that gets this action's old one.
func assign(column: Column, action: Action, new_code: int) -> void:
	var old_code := _codes[column][action]
	for other: int in ([Column.GAMEPAD] if column == Column.GAMEPAD else [Column.LEFT_KEYS, Column.RIGHT_KEYS]):
		var place := _codes[other].find(new_code)
		if place >= 0:
			_codes[other][place] = old_code
	_codes[column][action] = new_code
	_save()


func reset() -> void:
	_codes = _defaults()
	_save()


func label(column: Column, action: Action) -> String:
	var value := code(column, action)
	if column == Column.GAMEPAD:
		return BUTTON_NAMES.get(value, "Button %d" % value)
	return OS.get_keycode_string(value as Key).replace("Kp ", "Numpad ")


## The gamepad control this event moves firmly, or NOTHING.
static func pad_code(event: InputEvent) -> int:
	if event is InputEventJoypadButton and event.is_pressed():
		var button := (event as InputEventJoypadButton).button_index
		return NOTHING if button in FIXED_BUTTONS else (button as int)
	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		if absf(motion.axis_value) > FIRM_PRESS:
			return AXIS + 2 * motion.axis + int(motion.axis_value > 0.0)
	return NOTHING


## The key this event presses, or NOTHING.
static func key_code(event: InputEvent) -> int:
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		var key := (event as InputEventKey).physical_keycode
		return NOTHING if key in FIXED_KEYS else (key as int)
	return NOTHING


## How far a control is pressed, from 0 to 1.
func strength(device: int, column: Column, action: Action) -> float:
	var value := code(column, action)
	if column != Column.GAMEPAD:
		return float(Input.is_physical_key_pressed(value as Key))
	if value < AXIS:
		return float(Input.is_joy_button_pressed(device, value as JoyButton))
	@warning_ignore("integer_division")
	var amount := Input.get_joy_axis(device, (value - AXIS) / 2 as JoyAxis) * (1.0 if value % 2 == 1 else -1.0)
	return clampf(inverse_lerp(STICK_DEAD_ZONE, 1.0, amount), 0.0, 1.0)


## True when no action uses this gamepad button.
func is_free(button: JoyButton) -> bool:
	return button not in _codes[Column.GAMEPAD]


func _save() -> void:
	var file := ConfigFile.new()
	for column: String in Column:
		for action: String in Action:
			file.set_value(column, action, _codes[Column[column]][Action[action]])
	var problem := file.save(FILE)
	if problem != OK:
		push_warning("Could not save the controls: %s" % error_string(problem))


## Missing or damaged entries keep their defaults.
func load_saved() -> void:
	var file := ConfigFile.new()
	if file.load(FILE) != OK:
		return  # Nothing saved yet.
	for column: String in Column:
		for action: String in Action:
			var value: Variant = file.get_value(column, action, NOTHING)
			if value is int and value != NOTHING:
				_codes[Column[column]][Action[action]] = value
