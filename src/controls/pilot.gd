class_name Pilot
extends RefCounted
## One player's controls: a gamepad, or one half of the keyboard.
## The keys are those of the 1985 Spacewar.

const LEFT_KEYS := -1
const RIGHT_KEYS := -2
const NO_DEVICE := -3
const COMPUTER := -4
const STICK_DEAD_ZONE := 0.25
const TRIGGER_PRESSED := 0.3
## Order: turn left, turn right, thrust, missile, beam, hyperspace, energy to shield, shield to energy.
const LEFT_LAYOUT: Array[Key] = [KEY_A, KEY_D, KEY_S, KEY_E, KEY_Q, KEY_X, KEY_C, KEY_Z]
const RIGHT_LAYOUT: Array[Key] = [KEY_KP_4, KEY_KP_6, KEY_KP_5, KEY_KP_9, KEY_KP_7, KEY_KP_2, KEY_KP_3, KEY_KP_1]

var device: int  ## A gamepad number, LEFT_KEYS, RIGHT_KEYS or COMPUTER.


func _init(source: int) -> void:
	device = source


## Returns the device whose fire-missile control this event presses, or NO_DEVICE.
static func joining_device(event: InputEvent) -> int:
	if not event.is_pressed() or event.is_echo():
		return NO_DEVICE
	if event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == JOY_BUTTON_A:
		return event.device
	if event is InputEventKey:
		var key := (event as InputEventKey).physical_keycode
		if key == LEFT_LAYOUT[3]:
			return LEFT_KEYS
		if key == RIGHT_LAYOUT[3]:
			return RIGHT_KEYS
	return NO_DEVICE


## People see the screen for themselves. Only the computer uses these arguments.
func read(_me: Ship, _enemy: Ship, _missiles: Array[Missile]) -> Orders:
	if device >= 0:
		return _read_pad()
	return _read_keys(LEFT_LAYOUT if device == LEFT_KEYS else RIGHT_LAYOUT)


func _read_keys(keys: Array[Key]) -> Orders:
	var orders := Orders.new()
	orders.turn = _pair(keys[1], keys[0])
	orders.thrust = Input.is_physical_key_pressed(keys[2])
	orders.missile = Input.is_physical_key_pressed(keys[3])
	orders.beam = Input.is_physical_key_pressed(keys[4])
	orders.hyperspace = Input.is_physical_key_pressed(keys[5])
	orders.transfer = _pair(keys[6], keys[7])
	return orders


func _pair(plus: Key, minus: Key) -> int:
	return int(Input.is_physical_key_pressed(plus)) - int(Input.is_physical_key_pressed(minus))


func _read_pad() -> Orders:
	var orders := Orders.new()
	var stick := Input.get_joy_axis(device, JOY_AXIS_LEFT_X)
	if absf(stick) > STICK_DEAD_ZONE:
		orders.turn = signf(stick) * inverse_lerp(STICK_DEAD_ZONE, 1.0, absf(stick))
	else:
		orders.turn = int(_held(JOY_BUTTON_DPAD_RIGHT)) - int(_held(JOY_BUTTON_DPAD_LEFT))
	orders.thrust = Input.get_joy_axis(device, JOY_AXIS_TRIGGER_RIGHT) > TRIGGER_PRESSED
	orders.missile = _held(JOY_BUTTON_A)
	orders.beam = _held(JOY_BUTTON_X)
	orders.hyperspace = _held(JOY_BUTTON_B)
	orders.transfer = int(_held(JOY_BUTTON_LEFT_SHOULDER)) - int(_held(JOY_BUTTON_RIGHT_SHOULDER))
	return orders


func _held(button: JoyButton) -> bool:
	return Input.is_joy_button_pressed(device, button)
