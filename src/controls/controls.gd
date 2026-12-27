class_name Controls
extends RefCounted
## Which button, stick, trigger or key does what. Players can change it, and it is saved.
## The keyboard defaults are the keys of the 1985 Spacewar.

signal changed(bindings: Array[PackedInt32Array], previous: Array[PackedInt32Array])

enum Action { TURN_LEFT, TURN_RIGHT, THRUST, TORPEDO, BEAM, HYPERSPACE, TO_SHIELD, TO_ENERGY }
enum Column { GAMEPAD, LEFT_KEYS, RIGHT_KEYS }

const FILE := "user://controls.cfg"
const NOTHING := -1
## A gamepad code is a button number, or AXIS + 2 * axis, plus 1 for the positive direction.
const AXIS := 1000
const STICK_DEAD_ZONE := 0.25
const FIRM_PRESS := 0.6  ## How far a stick or trigger must move to be chosen.
const MENU_KEYBOARD := -1
const NOT_DIGITAL := Vector2i(-2, -1)
const FIXED_BUTTONS: Array[JoyButton] = [JOY_BUTTON_START, JOY_BUTTON_BACK, JOY_BUTTON_GUIDE]
const FIXED_KEYS: Array[Key] = [KEY_ESCAPE, KEY_P, KEY_TAB, KEY_ENTER, KEY_KP_ENTER, KEY_BACKSPACE, KEY_F3, KEY_F4, KEY_F11]
const ARROW_KEYS: Array[int] = [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]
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
var _menu_held: Dictionary[Vector2i, bool] = {}
var _menu_held_axes: Dictionary[Vector2i, bool] = {}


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
	if not _valid_code(column, new_code):
		return
	var previous := _snapshot()
	var old_code := _codes[column][action]
	for other: int in ([Column.GAMEPAD] if column == Column.GAMEPAD else [Column.LEFT_KEYS, Column.RIGHT_KEYS]):
		var place := _codes[other].find(new_code)
		if place >= 0:
			_codes[other][place] = old_code
	_codes[column][action] = new_code
	_save()
	if _codes != previous:
		changed.emit(_snapshot(), previous)


func reset() -> void:
	var previous := _snapshot()
	_codes = _defaults()
	_save()
	if _codes != previous:
		changed.emit(_snapshot(), previous)


func _snapshot() -> Array[PackedInt32Array]:
	var result: Array[PackedInt32Array] = []
	for codes in _codes:
		result.append(codes.duplicate())
	return result


func label(column: Column, action: Action) -> String:
	var value := code(column, action)
	if column == Column.GAMEPAD:
		return BUTTON_NAMES.get(value, "Button %d" % value)
	var key := value as Key
	var name := OS.get_keycode_string(key)
	# Keep keypad positions named even when the layout translates one to a navigation key.
	if DisplayServer.get_name() != "headless" and not name.begins_with("Kp "):
		var mapped := DisplayServer.keyboard_get_label_from_physical(key)
		if mapped != KEY_NONE:
			name = OS.get_keycode_string(mapped)
	return name.replace("Kp ", "Numpad ")


func start_join_label(column: Column) -> String:
	var key := label(column, Action.TORPEDO)
	return "Shift+" + key if code(column, Action.TORPEDO) in ARROW_KEYS else key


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
func strength(device: int, column: Column, action: Action, mask_menu_axis: bool = true) -> float:
	var value := code(column, action)
	if column != Column.GAMEPAD:
		return float(not _menu_held.has(Vector2i(MENU_KEYBOARD, value)) and Input.is_physical_key_pressed(value as Key))
	if value < AXIS:
		return float(button_held(device, value as JoyButton))
	# Both direction codes divide to the same axis, discarding the direction bit.
	@warning_ignore("integer_division")
	var axis := ((value - AXIS) / 2) as JoyAxis
	var position := Input.get_joy_axis(device, axis)
	var control := Vector2i(device, axis)
	if mask_menu_axis and _menu_held_axes.has(control):
		if absf(position) <= STICK_DEAD_ZONE:
			_menu_held_axes.erase(control)
		return 0.0
	var amount := position * (1.0 if value % 2 == 1 else -1.0)
	return clampf(inverse_lerp(STICK_DEAD_ZONE, 1.0, amount), 0.0, 1.0)


func button_held(device: int, button: JoyButton) -> bool:
	return not _menu_held.has(Vector2i(device, button)) and Input.is_joy_button_pressed(device, button)


func hold_menu_press(event: InputEvent) -> void:
	var control := _digital_control(event)
	if control != NOT_DIGITAL and event.is_pressed():
		_menu_held[control] = true


func hold_menu_axes(devices: Array[int]) -> void:
	_menu_held_axes.clear()
	for device in devices:
		for axis in JOY_AXIS_MAX:
			if absf(Input.get_joy_axis(device, axis as JoyAxis)) > STICK_DEAD_ZONE:
				_menu_held_axes[Vector2i(device, axis)] = true


## The gameplay poll and event routing both leave menu presses alone up to release.
func was_menu_press(event: InputEvent) -> bool:
	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		if absf(motion.axis_value) <= STICK_DEAD_ZONE:
			_menu_held_axes.erase(Vector2i(event.device, motion.axis))
		return false
	var control := _digital_control(event)
	if not _menu_held.has(control):
		return false
	if event.is_echo():
		return true
	# A fresh press can follow a release missed while the window was out of focus.
	_menu_held.erase(control)
	return not event.is_pressed()


func release_device(device: int) -> void:
	for control: Vector2i in _menu_held.keys():
		if control.x == device:
			_menu_held.erase(control)
	for control: Vector2i in _menu_held_axes.keys():
		if control.x == device:
			_menu_held_axes.erase(control)


static func _digital_control(event: InputEvent) -> Vector2i:
	if event is InputEventKey:
		return Vector2i(MENU_KEYBOARD, (event as InputEventKey).physical_keycode)
	if event is InputEventJoypadButton:
		return Vector2i(event.device, (event as InputEventJoypadButton).button_index)
	return NOT_DIGITAL


## True when no action uses this gamepad button.
func is_free(button: JoyButton) -> bool:
	return button not in _codes[Column.GAMEPAD]


func is_key_free(key: Key) -> bool:
	return key not in _codes[Column.LEFT_KEYS] and key not in _codes[Column.RIGHT_KEYS]


func _save() -> void:
	var file := ConfigFile.new()
	for column: String in Column:
		for action: String in Action:
			file.set_value(column, action, _codes[Column[column]][Action[action]])
	var problem := file.save(FILE)
	if problem != OK:
		push_warning("Could not save the controls: %s" % error_string(problem))


## Missing entries use defaults. An invalid group goes back to defaults as a whole.
func load_saved() -> void:
	_codes = _defaults()
	var file := ConfigFile.new()
	var result := file.load(FILE)
	if result == ERR_FILE_NOT_FOUND:
		return
	if result != OK:
		push_warning("Could not load saved controls: %s. Using defaults." % error_string(result))
		return
	_load_group(file, [Column.GAMEPAD], "gamepad")
	_load_group(file, [Column.LEFT_KEYS, Column.RIGHT_KEYS], "keyboard")


func _load_group(file: ConfigFile, columns: Array[Column], group: String) -> void:
	var loaded: Array[PackedInt32Array] = []
	var used: Dictionary[int, bool] = {}
	for column in columns:
		var codes := _codes[column].duplicate()
		var section := str(Column.find_key(column))
		for slot: int in Action.values():
			var action := str(Action.find_key(slot))
			if slot == Action.TORPEDO and not file.has_section_key(section, action):
				action = "MISSILE"  # Binding name in existing controls files.
			var value: Variant = file.get_value(section, action, codes[slot])
			var saved_code := NOTHING
			if value is int:
				saved_code = value
			if column == Column.GAMEPAD and saved_code in [JOY_BUTTON_START, JOY_BUTTON_BACK]:
				codes[slot] = NOTHING
				continue
			if not _valid_code(column, saved_code) or used.has(saved_code):
				push_warning("Invalid saved %s controls. Using defaults for this group." % group)
				return
			codes[slot] = saved_code
			used[saved_code] = true
		loaded.append(codes)
	for i in columns.size():
		if columns[i] == Column.GAMEPAD:
			for slot in loaded[i].size():
				if loaded[i][slot] == NOTHING:
					var fallback := _codes[Column.GAMEPAD][slot]
					for candidate: int in _codes[Column.GAMEPAD]:
						if not used.has(fallback):
							break
						fallback = candidate
					loaded[i][slot] = fallback
					used[fallback] = true
		_codes[columns[i]] = loaded[i]


func _valid_code(column: Column, value: int) -> bool:
	if column == Column.GAMEPAD:
		if value >= AXIS:
			return value < AXIS + JOY_AXIS_MAX * 2
		return value >= 0 and value < JOY_BUTTON_MAX and value not in FIXED_BUTTONS
	if value <= KEY_NONE or value >= KEY_UNKNOWN or value in FIXED_KEYS:
		return false
	return OS.find_keycode_from_string(OS.get_keycode_string(value as Key)) == value
