class_name Pilot
extends RefCounted
## One player's hands on the controls: a gamepad, or one half of the keyboard.

const LEFT_KEYS := -1
const RIGHT_KEYS := -2
const NO_DEVICE := -3
const COMPUTER := -4
const PRESSED := 0.2
const TORPEDO_REARM := (0.30 - Controls.STICK_DEAD_ZONE) / (1.0 - Controls.STICK_DEAD_ZONE)

var device: int  ## A gamepad number, LEFT_KEYS, RIGHT_KEYS or COMPUTER.
var _controls: Controls
var _column := Controls.Column.GAMEPAD
var _waiting_for_release: Array[Controls.Action] = []
var _torpedo_down := false
var _torpedo_presses := 0


func _init(source: int, controls: Controls) -> void:
	device = source
	_controls = controls
	if device == LEFT_KEYS:
		_column = Controls.Column.LEFT_KEYS
	elif device == RIGHT_KEYS:
		_column = Controls.Column.RIGHT_KEYS
	if _controls != null:
		for action: Controls.Action in [Controls.Action.BEAM, Controls.Action.HYPERSPACE]:
			if _held(action):
				_waiting_for_release.append(action)
		reset_torpedo_input()


## The device that asks to join with this event, or NO_DEVICE. Gamepads always join with A,
## and each side of the keyboard with its torpedo key. On the start screen, bare arrows navigate.
static func joining_device(event: InputEvent, controls: Controls, start_screen: bool) -> int:
	if not event.is_pressed() or event.is_echo():
		return NO_DEVICE
	if event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == JOY_BUTTON_A:
		return event.device
	if event is InputEventKey:
		var key_event := event as InputEventKey
		var key := key_event.physical_keycode as int
		if start_screen and key in Controls.ARROW_KEYS and not key_event.shift_pressed:
			return NO_DEVICE
		if key == controls.code(Controls.Column.LEFT_KEYS, Controls.Action.TORPEDO):
			return LEFT_KEYS
		if key == controls.code(Controls.Column.RIGHT_KEYS, Controls.Action.TORPEDO):
			return RIGHT_KEYS
	return NO_DEVICE


## People see the screen for themselves. Only the computer uses these arguments.
func read(_me: ShipState, _enemy: ShipState, _torpedoes: Array[TorpedoState]) -> Orders:
	var orders := Orders.new()
	orders.turn = _strength(Controls.Action.TURN_RIGHT) - _strength(Controls.Action.TURN_LEFT)
	if _column == Controls.Column.GAMEPAD:  # The D-pad steers as well, unless it was given another job.
		orders.turn += float(_steers(JOY_BUTTON_DPAD_RIGHT)) - float(_steers(JOY_BUTTON_DPAD_LEFT))
	orders.turn = clampf(orders.turn, -1.0, 1.0)
	orders.thrust = _held(Controls.Action.THRUST)
	if _column == Controls.Column.GAMEPAD and _controls.code(_column, Controls.Action.TORPEDO) >= Controls.AXIS:
		_update_torpedo_axis()
	else:
		_torpedo_down = _held(Controls.Action.TORPEDO)
	orders.torpedo_presses = _torpedo_presses
	_torpedo_presses = 0
	orders.torpedo_held = _torpedo_down
	orders.beam = _held_after_join(Controls.Action.BEAM)
	orders.hyperspace = _held_after_join(Controls.Action.HYPERSPACE)
	var to_shield := _held(Controls.Action.TO_SHIELD)
	var to_energy := _held(Controls.Action.TO_ENERGY)
	orders.transfer = int(to_shield) - int(to_energy)
	orders.manual_transfer = to_shield or to_energy
	return orders


func reset_torpedo_input() -> void:
	_torpedo_presses = 0
	_torpedo_down = not _torpedo_released(_torpedo_strength())


## Count taps even when press and release arrive between two physics ticks.
func note_torpedo_input(event: InputEvent) -> void:
	var bound := _controls.code(_column, Controls.Action.TORPEDO)
	var down := false
	if event is InputEventKey and device < 0:
		if (event as InputEventKey).physical_keycode != bound or event.is_echo():
			return
		down = event.is_pressed()
	elif event is InputEventJoypadButton and event.device == device:
		if (event as InputEventJoypadButton).button_index != bound:
			return
		down = event.is_pressed()
	elif event is InputEventJoypadMotion and event.device == device:
		var axis_code := Controls.AXIS + 2 * (event as InputEventJoypadMotion).axis
		if bound != axis_code and bound != axis_code + 1:
			return
		_update_torpedo_axis()
		return
	else:
		return
	if down and not _torpedo_down:
		_torpedo_presses += 1
	_torpedo_down = down


func _update_torpedo_axis() -> void:
	var strength := _torpedo_strength()
	if _torpedo_released(strength):
		_torpedo_down = false
	elif strength > PRESSED and not _torpedo_down:
		_torpedo_down = true
		_torpedo_presses += 1


static func _torpedo_released(strength: float) -> bool:
	return strength <= TORPEDO_REARM or is_equal_approx(strength, TORPEDO_REARM)


func _torpedo_strength() -> float:
	# This latch handles menu-held triggers at its own release point.
	return _controls.strength(device, _column, Controls.Action.TORPEDO, false)


func _strength(action: Controls.Action) -> float:
	return _controls.strength(device, _column, action)


func _held(action: Controls.Action) -> bool:
	return _strength(action) > PRESSED


## A control held on joining cannot fire or jump until released.
func _held_after_join(action: Controls.Action) -> bool:
	var held := _held(action)
	if action not in _waiting_for_release:
		return held
	if not held:
		_waiting_for_release.erase(action)
	return false


func _steers(button: JoyButton) -> bool:
	return _controls.is_free(button) and _controls.button_held(device, button)
