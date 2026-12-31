class_name ControlsPanel
extends PanelContainer
## The start screen, Options and the control bindings page.

signal level_changed(seat: int, level: RobotProfile.Level)
signal map_changed(layout: Field.Map)
signal hull_changed(seat: int, hull: ShipProfile.Kind)
signal start_ship_changed(seat: int, step: int)
signal agent_access_changed(enabled: bool)
signal warning_voices_changed(enabled: bool)
signal course_line_changed(enabled: bool)
signal copilot_permission_changed(seat: int, enabled: bool)
signal fullscreen_requested
signal end_requested
signal quit_requested
signal closed(resume: bool)

enum Row { ROBOT_A, ROBOT_B, AGENT, COPILOT_A, COPILOT_B, VOICES, COURSE_LINE, FULLSCREEN, CONTROLS, END, QUIT, MAP, TYPE_A, TYPE_B, STORY }

const ACTIONS: Array[String] = ["Turn left", "Turn right", "Thrust", "Torpedo", "Beam", "Hyperspace",
	"Energy to shield", "Shield to energy"]
const COLUMNS := 3
const HEADING := "[cell padding=14,1,14,1][color=#ffc27a]%s[/color][/cell]"
const CELL := "[cell padding=14,1,14,1]%s[/cell]"
const CHOSEN_CELL := "[cell padding=14,1,14,1 bg=#7a4a18]%s[/cell]"
const STICK_REST := 0.3

var is_editing := false
var story_mission := 0
var _controls: Controls
var _levels: Array[RobotProfile.Level]
var _hulls: Array[ShipProfile.Kind]
var _copilots: Array[CoPilot]
var _pilots: Array[Pilot] = []
var _rows: Array[Row] = []
var _in_match := false
var _story_options := false
var _option_rows: Array[Row] = []
var _fullscreen := false
var _agent_enabled := false
var _agent_status := "Off"
var _agent_address := ""
var _agent_saved := true
var _warning_voices := true
var _course_line := false
var _row := 0
var _start_row := 0
var _start_rows: Array[Row] = []
var _map := Field.Map.BLACK_HOLE
var _action := 0
var _column := Controls.Column.GAMEPAD
var _gamepad := -1
var _bindings := false
var _confirming := false
var _is_waiting := false
var _pushed_axes: Dictionary[Vector2i, bool] = {}
var _left_sticks_pushed: Dictionary[int, bool] = {}

@onready var _text: RichTextLabel = $Controls


func setup(controls: Controls, levels: Array[RobotProfile.Level], copilots: Array[CoPilot], hulls: Array[ShipProfile.Kind], desktop: bool, can_quit: bool) -> void:
	_controls = controls
	_levels = levels
	_copilots = copilots
	_hulls = hulls
	_rows.assign([Row.ROBOT_A, Row.ROBOT_B])
	if desktop:
		_rows.append_array([Row.AGENT, Row.COPILOT_A, Row.COPILOT_B])
	_start_rows.assign(_rows)
	_start_rows.push_front(Row.STORY)
	_start_rows.append_array([Row.MAP, Row.TYPE_A, Row.TYPE_B])
	_rows.append_array([Row.VOICES, Row.COURSE_LINE])
	if desktop:
		_rows.append(Row.FULLSCREEN)
	_rows.append_array([Row.CONTROLS, Row.END])
	if can_quit:
		_rows.append(Row.QUIT)


func show_agent_access(enabled: bool, status: String, address: String) -> void:
	_agent_enabled = enabled
	_agent_status = status
	_agent_address = address
	_refresh()


func show_state(pilots: Array[Pilot], in_match: bool, fullscreen: bool, warning_voices: bool, course_line: bool) -> void:
	_pilots = pilots
	_in_match = in_match
	_fullscreen = fullscreen
	_warning_voices = warning_voices
	_course_line = course_line
	_refresh()


func show_map(layout: Field.Map) -> void:
	_map = layout
	_refresh()


func robot_level(seat: int) -> String:
	var robot := _robot(seat)
	return robot.profile.label() if robot != null else RobotProfile.NAMES[_levels[seat]]


func start_seat() -> int:
	var row := _start_rows[_start_row]
	if row == Row.ROBOT_A or row == Row.ROBOT_B:
		return int(row) - Row.ROBOT_A
	return int(row) - Row.TYPE_A if row == Row.TYPE_A or row == Row.TYPE_B else -1


func story_selected() -> bool:
	return _start_rows[_start_row] == Row.STORY


func reset_start() -> void:
	_start_row = _start_rows.find(Row.ROBOT_A)
	_gamepad = -1
	_pushed_axes.clear()
	_sync_left_sticks()


func _robot(seat: int) -> ComputerPilot:
	return _pilots[seat] as ComputerPilot if seat < _pilots.size() else null


func show_agent_save_status(saved: bool) -> void:
	if _agent_saved != saved:
		_agent_saved = saved
		_refresh()


func open(gamepad: int, story: bool = false) -> void:
	is_editing = true
	_story_options = story
	_option_rows.assign(_rows.slice(2) if story else _rows)
	_bindings = false
	_confirming = false
	_is_waiting = false
	_gamepad = gamepad
	_row = 0
	_action = 0
	_pushed_axes.clear()
	_sync_left_sticks()
	_column = Controls.Column.GAMEPAD if gamepad >= 0 else Controls.Column.LEFT_KEYS
	_refresh()


func close() -> void:
	is_editing = false


func release_gamepad(device: int) -> void:
	if _gamepad == device:
		_gamepad = -1
	_left_sticks_pushed.erase(device)
	for control: Vector2i in _pushed_axes.keys():
		if control.x == device:
			_pushed_axes.erase(control)


func accepts_pad(device: int) -> bool:
	return _gamepad < 0 or _gamepad == device


func _sync_left_sticks() -> void:
	var devices := Input.get_connected_joypads()
	for device: int in _left_sticks_pushed:
		if device not in devices:
			devices.append(device)
	for device in devices:
		var axes := _left_stick(device).abs()
		var strongest := maxf(axes.x, axes.y)
		if strongest < STICK_REST:
			_left_sticks_pushed.erase(device)
		elif strongest > Controls.FIRM_PRESS:
			_left_sticks_pushed[device] = true


static func _left_stick(device: int) -> Vector2:
	return Vector2(Input.get_joy_axis(device, JOY_AXIS_LEFT_X), Input.get_joy_axis(device, JOY_AXIS_LEFT_Y))


func start_direction(event: InputEvent) -> Vector2i:
	return Vector2i.ZERO if _is_resting(event) else _direction(event)


## Sample both axes after the input batch, so a diagonal counts as one ignored push.
func start_stick_direction(device: int) -> Vector2i:
	var stick := _left_stick(device)
	var amount := stick.abs()
	var strongest := maxf(amount.x, amount.y)
	if strongest < STICK_REST:
		_left_sticks_pushed.erase(device)
	if strongest <= Controls.FIRM_PRESS or _left_sticks_pushed.has(device):
		return Vector2i.ZERO
	_left_sticks_pushed[device] = true
	if minf(amount.x, amount.y) >= STICK_REST:
		return Vector2i.ZERO
	return Vector2i(int(signf(stick.x)), 0) if amount.x > amount.y else Vector2i(0, int(signf(stick.y)))


func move_at_start(direction: Vector2i) -> void:
	var row := _start_rows[_start_row]
	if direction.y != 0:
		_start_row = posmod(_start_row + direction.y, _start_rows.size())
	elif row == Row.STORY:
		story_mission = posmod(story_mission + direction.x, StoryMission.TITLES.size())
	elif row == Row.ROBOT_A or row == Row.ROBOT_B:
		start_ship_changed.emit(int(row) - Row.ROBOT_A, direction.x)
	else:
		_choose(row, direction.x, false)
	_refresh()


func handle(event: InputEvent) -> void:
	if _is_resting(event):
		return
	var from_gamepad := event is InputEventJoypadButton or event is InputEventJoypadMotion
	if from_gamepad and not accepts_pad(event.device):
		return
	if from_gamepad and _gamepad < 0:
		_gamepad = event.device
	if _is_key(event, KEY_P) or _is_button(event, JOY_BUTTON_START):
		closed.emit(true)
	elif _is_waiting:
		_take(event)
	else:
		_navigate(event)
	_refresh()


## One stick push counts once, until it returns to rest.
func _is_resting(event: InputEvent) -> bool:
	if event is not InputEventJoypadMotion:
		return not event.is_pressed() or event.is_echo()
	var motion := event as InputEventJoypadMotion
	var left_stick := motion.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]
	var control := Vector2i(event.device, motion.axis)
	if absf(motion.axis_value) < STICK_REST:
		_pushed_axes.erase(control)
		if left_stick:
			var axes := _left_stick(event.device).abs()
			if maxf(axes.x, axes.y) < STICK_REST:
				_left_sticks_pushed.erase(event.device)
	if absf(motion.axis_value) <= Controls.FIRM_PRESS or _pushed_axes.has(control):
		return true
	_pushed_axes[control] = true
	if not left_stick:
		return false
	var ignore := _left_sticks_pushed.has(event.device) and not _is_waiting
	_left_sticks_pushed[event.device] = true
	return ignore


func _take(event: InputEvent) -> void:
	if _is_key(event, KEY_ESCAPE) or _is_key(event, KEY_TAB) or _is_button(event, JOY_BUTTON_BACK):
		_is_waiting = false
		return
	var code := Controls.pad_code(event) if _column == Controls.Column.GAMEPAD else Controls.key_code(event)
	if code != Controls.NOTHING:
		_controls.assign(_column, _action as Controls.Action, code)
		_is_waiting = false


func _navigate(event: InputEvent) -> void:
	if _is_key(event, KEY_ESCAPE) or _is_key(event, KEY_TAB) \
			or _is_button(event, JOY_BUTTON_B) or _is_button(event, JOY_BUTTON_BACK):
		if _confirming:
			_confirming = false
		elif _bindings:
			_bindings = false
		else:
			closed.emit(false)
		return
	var confirm := _is_key(event, KEY_ENTER) or _is_button(event, JOY_BUTTON_A)
	if _confirming:
		if confirm:
			if _option_rows[_row] == Row.END:
				end_requested.emit()
			else:
				quit_requested.emit()
		return
	var direction := _direction(event)
	if _bindings:
		_move_bindings(event, direction, confirm)
	elif direction.y != 0:
		_row = posmod(_row + direction.y, _option_rows.size())
	else:
		_choose(_option_rows[_row], direction.x, confirm)


func _move_bindings(event: InputEvent, direction: Vector2i, confirm: bool) -> void:
	if direction.y != 0:
		_action = posmod(_action + direction.y, ACTIONS.size())
	elif direction.x != 0:
		_column = posmod(_column + direction.x, COLUMNS) as Controls.Column
	elif _is_key(event, KEY_DELETE) or _is_button(event, JOY_BUTTON_X):
		_controls.reset()
	elif confirm:
		_is_waiting = true


func _choose(row: Row, step: int, confirm: bool) -> void:
	if step == 0 and not confirm:
		return
	match row:
		Row.ROBOT_A, Row.ROBOT_B:
			var seat := int(row) - Row.ROBOT_A
			var robot := _robot(seat)
			var level := robot.profile.level if robot != null else _levels[seat]
			level = posmod(level + (-1 if step < 0 else 1), RobotProfile.NAMES.size()) as RobotProfile.Level
			level_changed.emit(seat, level)
		Row.TYPE_A, Row.TYPE_B:
			var seat := int(row) - Row.TYPE_A
			var hull := posmod(_hulls[seat] + step, ShipProfile.NAMES.size()) as ShipProfile.Kind
			hull_changed.emit(seat, hull)
		Row.MAP:
			map_changed.emit(posmod(_map + step, Field.MAP_NAMES.size()) as Field.Map)
		Row.AGENT:
			agent_access_changed.emit(not _agent_enabled)
		Row.COPILOT_A, Row.COPILOT_B:
			var seat := int(row) - Row.COPILOT_A
			copilot_permission_changed.emit(seat, not _copilots[seat].allowed)
		Row.VOICES:
			warning_voices_changed.emit(not _warning_voices)
		Row.COURSE_LINE:
			course_line_changed.emit(not _course_line)
		Row.FULLSCREEN:
			fullscreen_requested.emit()
		Row.CONTROLS:
			if confirm:
				_bindings = true
		Row.END:
			if confirm:
				if _in_match:
					_confirming = true
				else:
					end_requested.emit()
		Row.QUIT:
			if confirm:
				_confirming = true


func _direction(event: InputEvent) -> Vector2i:
	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		if motion.axis == JOY_AXIS_LEFT_X:
			return Vector2i(int(signf(motion.axis_value)), 0)
		if motion.axis == JOY_AXIS_LEFT_Y:
			return Vector2i(0, int(signf(motion.axis_value)))
	if _is_key(event, KEY_UP) or _is_button(event, JOY_BUTTON_DPAD_UP):
		return Vector2i.UP
	if _is_key(event, KEY_DOWN) or _is_button(event, JOY_BUTTON_DPAD_DOWN):
		return Vector2i.DOWN
	if _is_key(event, KEY_LEFT) or _is_button(event, JOY_BUTTON_DPAD_LEFT):
		return Vector2i.LEFT
	if _is_key(event, KEY_RIGHT) or _is_button(event, JOY_BUTTON_DPAD_RIGHT):
		return Vector2i.RIGHT
	return Vector2i.ZERO


func _is_key(event: InputEvent, key: Key) -> bool:
	return event is InputEventKey and (event as InputEventKey).physical_keycode == key


func _is_button(event: InputEvent, button: JoyButton) -> bool:
	return event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == button


func _row_text(row: Row) -> PackedStringArray:
	match row:
		Row.ROBOT_A: return ["Ship A robot", "< %s >" % robot_level(0)]
		Row.ROBOT_B: return ["Ship B robot", "< %s >" % robot_level(1)]
		Row.AGENT:
			var status := _agent_status
			if not is_editing and not _agent_address.is_empty():
				status += " · " + _agent_address
			if not _agent_saved:
				status += ", not saved"
			return ["Agent access", "< %s >" % status]
		Row.COPILOT_A, Row.COPILOT_B:
			var seat := int(row) - Row.COPILOT_A
			return ["Co-pilot %s" % "AB"[seat], "< On >" if _copilots[seat].allowed else "< Off >"]
		Row.TYPE_A, Row.TYPE_B:
			var seat := int(row) - Row.TYPE_A
			return ["Ship %s type" % "AB"[seat], "< %s >" % ShipProfile.NAMES[_hulls[seat]]]
		Row.MAP: return ["Map", "< %s >" % Field.MAP_NAMES[_map]]
		Row.VOICES: return ["Warning voices", "< On >" if _warning_voices else "< Off >"]
		Row.COURSE_LINE: return ["Course line", "< On >" if _course_line else "< Off >"]
		Row.FULLSCREEN: return ["Full screen", "< On >" if _fullscreen else "< Off >"]
		Row.CONTROLS: return ["Controls", "Change bindings"]
		Row.END:
			if _story_options and is_editing:
				return ["End story", ""]
			return ["End match" if _in_match else "Clear seats", ""]
		Row.STORY: return ["Story", "< %s >" % StoryMission.TITLES[story_mission]]
		Row.QUIT: return ["Quit game", ""]
	return []


func _refresh() -> void:
	if not is_editing:
		if not _in_match:
			_show_start()
		return
	if _bindings:
		_show_bindings()
		return
	var cells := ""
	for index in _option_rows.size():
		var words := _row_text(_option_rows[index])
		var cell := CHOSEN_CELL if index == _row else CELL
		cells += cell % words[0] + cell % words[1]
	var hint := "D-pad, left stick or arrows: move or change      A or Enter: choose\nB, Back or Esc: close      Start or P: resume"
	if _confirming:
		hint = "%s?  A or Enter: confirm      B, Back or Esc: cancel" % _row_text(_option_rows[_row])[0]
	_text.text = "[center]Options\n[table=2]%s[/table]\n%s[/center]" % [cells, hint]


func _show_start() -> void:
	var cells := ""
	for i in _start_rows.size():
		var row := _start_rows[i]
		var words := _start_ship(int(row) - Row.ROBOT_A) if row == Row.ROBOT_A or row == Row.ROBOT_B else _row_text(row)
		var cell := CHOSEN_CELL if i == _start_row else CELL
		cells += cell % words[0] + cell % words[1]
	var join_keys := "%s or %s" % [
		_controls.start_join_label(Controls.Column.LEFT_KEYS), _controls.start_join_label(Controls.Column.RIGHT_KEYS)]
	var hint := "D-pad, left stick or arrows: move or change\n"
	hint += "A or %s: join      B: leave      Y: add computer\n" % join_keys
	if story_selected():
		hint = "← / →: choose mission      A, Start or Enter: play Story      Back or Tab: Options"
	else:
		hint += "Start or Enter: play duel      Back or Tab: Options"
	_text.text = "[center][table=2]%s[/table]\n%s[/center]" % [cells, hint]


func _start_ship(seat: int) -> PackedStringArray:
	var pilot := _pilots[seat] if seat < _pilots.size() else null
	var who := "Open"
	if pilot is ComputerPilot:
		who = "Robot: " + robot_level(seat)
	elif pilot != null:
		return ["Ship %s" % "AB"[seat], "Player"]
	return ["Ship %s" % "AB"[seat], "< %s >" % who]


func _show_bindings() -> void:
	var cells := HEADING % "" + HEADING % "Gamepad" + HEADING % "Keyboard, left" + HEADING % "Keyboard, right"
	for row in ACTIONS.size():
		cells += HEADING % ACTIONS[row]
		for column in COLUMNS:
			var chosen := row == _action and column == _column
			var words := _controls.label(column as Controls.Column, row as Controls.Action)
			cells += (CHOSEN_CELL if chosen else CELL) % ("Press it now" if chosen and _is_waiting else words)
	var hint := "D-pad, left stick or arrows: move      A or Enter: change\nX or Delete: reset controls      B, Back or Esc: back"
	if _is_waiting:
		hint = "Press the new control      Back or Esc: cancel"
	_text.text = "[center]Controls\n[table=4]%s[/table]\n%s[/center]" % [cells, hint]
