class_name Overworld
extends CampaignScene
## The chart, one journey at a time, and the view on arrival.

signal mission_requested(mission: int)
signal backdrop_changed(layout: Field.Map)

enum Phase { MAP, JOURNEY, PLACE }

const INTRO_SECONDS := 2.7
const INTRO_LINES_AT: Array[float] = [0.0, 3.1, 5.1]
const INTRO_DIALOGUE_SECONDS := 7.9
const NAV_FACE := preload("res://assets/story/portraits/nav-calm.webp")
const OPS_FACE := preload("res://assets/story/portraits/ops-calm.webp")
const KID_FACE := preload("res://assets/story/portraits/fugitive-calm.webp")
const SCAN_SECONDS := 1.05
const HOLD_SECONDS := .65

var phase := Phase.MAP
var _fleet: CampaignProgress
var _log: SessionLog
var _focus := -1
var _last_heading := Vector2i.ZERO
var _destination := -1
var _time := 0.0
var _zoom := 0.0
var _intro_age := 0.0
var _turn_caption := false
var _lines: Array[MissionLines.Line] = []
var _line := 0
var _scan_age := -1.0
var _accept_down := false
var _skip_age := -1.0
var _show_text := true

@onready var _map: OverworldMap = $HUD/Chart
@onready var _journey: StoryJourney = $Journey
@onready var _places: OverworldPlaces = $Places
@onready var _readout: Control = $HUD/Readout
@onready var _speed: Label = $HUD/Readout/Speed
@onready var _subtitle: Label = $HUD/Subtitle
@onready var _turn_line: Label = $HUD/TurnLine
@onready var _view: Control = $HUD/View
@onready var _view_line: Label = $HUD/View/Line
@onready var _view_title: Label = $HUD/View/Title
@onready var _view_portrait: TextureRect = $HUD/View/Portrait
@onready var _view_hint: Label = $HUD/View/Hint


func begin(session_log: SessionLog, progress: CampaignProgress) -> void:
	_log = session_log
	_fleet = progress
	_zoom = INTRO_SECONDS if progress.has_opened_map else 0.0
	_intro_age = INTRO_DIALOGUE_SECONDS if progress.has_opened_map else 0.0
	progress.has_opened_map = true
	_open_map()


func is_scene() -> bool:
	return true


func backdrop() -> Field.Map:
	if _fleet != null and phase == Phase.PLACE and _fleet.chart.stars[_fleet.star].kind == StarChart.Kind.HOLE:
		return Field.Map.BLACK_HOLE
	return Field.Map.DEEP_SPACE


func show_captions(enabled: bool) -> void:
	_show_text = enabled
	_map.caption_visibility(enabled)
	_readout.visible = enabled and phase == Phase.JOURNEY
	_view.visible = enabled and phase == Phase.PLACE
	_show_subtitle()


func release_input() -> void:
	_accept_down = false
	_skip_age = -1.0


func handle(event: InputEvent, direction: Vector2i) -> bool:
	if direction != Vector2i.ZERO and phase == Phase.MAP:
		_choose(direction)
		return true
	var key := event as InputEventKey
	var button := event as InputEventJoypadButton
	var accept := (key != null and key.physical_keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]) \
		or (button != null and button.button_index == JOY_BUTTON_A)
	var scan := (key != null and key.physical_keycode == KEY_S) \
		or (button != null and button.button_index == JOY_BUTTON_X)
	var start := button != null and button.button_index == JOY_BUTTON_START
	if phase == Phase.JOURNEY and (accept or start):
		if not event.is_echo():
			_skip_age = 0.0 if event.is_pressed() else -1.0
		return true
	if phase == Phase.MAP and scan:
		if event.is_pressed() and not event.is_echo() and _scan_age < 0.0:
			_finish_intro()
			_scan_age = 0.0
		return true
	if accept:
		if event.is_echo():
			return true
		if event.is_pressed():
			_accept_down = true
		elif _accept_down:
			_accept_down = false
			if phase == Phase.MAP:
				if _zoom < INTRO_SECONDS:
					_finish_intro()
				else:
					_start_journey()
			elif phase == Phase.PLACE:
				_line += 1
				if _line < _lines.size():
					_show_place_line()
				else:
					_open_map()
		return true
	return false


func _process(delta: float) -> void:
	if _fleet == null:
		return
	_time += delta
	match phase:
		Phase.MAP:
			if _intro_age < INTRO_DIALOGUE_SECONDS:
				_intro_age += delta
			else:
				_zoom = minf(_zoom + delta, INTRO_SECONDS)
			_show_subtitle()
			if _scan_age >= 0.0:
				_scan_age += delta
				if _scan_age >= SCAN_SECONDS:
					_complete_scan()
			_draw_map()
		Phase.JOURNEY:
			if _skip_age >= 0.0:
				_skip_age += delta
				if _skip_age >= HOLD_SECONDS:
					_arrive(true)
					return
			if _journey.advance(delta):
				_arrive(false)
				return
			if _journey.turning() and not _fleet.has_seen_turn:
				_fleet.has_seen_turn = true
				_turn_caption = true
			_show_speed()
			_show_subtitle()
		Phase.PLACE:
			_places.advance(delta)


func _open_map() -> void:
	phase = Phase.MAP
	release_input()
	_scan_age = -1.0
	_last_heading = Vector2i.ZERO
	_focus = StarChart.neighbours(_fleet.star)[0]
	_places.hide()
	_journey.hide()
	_map.show()
	backdrop_changed.emit(backdrop())
	show_captions(_show_text)
	_draw_map()


func _draw_map() -> void:
	_map.display(_fleet, _focus, smoothstep(0.0, INTRO_SECONDS, _zoom), _scan_age / SCAN_SECONDS, _time)


func _finish_intro() -> void:
	_intro_age = INTRO_DIALOGUE_SECONDS
	_zoom = INTRO_SECONDS
	_show_subtitle()


func _show_subtitle() -> void:
	_subtitle.hide()
	_turn_line.visible = _show_text and phase == Phase.JOURNEY and _turn_caption and _journey.show_turn_caption()
	if not _show_text:
		return
	if phase == Phase.MAP and _intro_age < INTRO_DIALOGUE_SECONDS:
		var index := 0
		for i in INTRO_LINES_AT.size():
			if _intro_age >= INTRO_LINES_AT[i]:
				index = i
		var line := _fleet.chart.opening[index]
		_subtitle.text = "%s   %s" % [MissionLines.NAMES[line.speaker], line.text]
		_subtitle.show()


func _choose(direction: Vector2i) -> void:
	_finish_intro()
	var choices := _fleet.chart.links_in_direction(_fleet.star, direction)
	if choices.is_empty():
		_last_heading = Vector2i.ZERO
		return
	var previous := choices.find(_focus) if _last_heading == direction else -1
	_focus = choices[(previous + 1) % choices.size()]
	_last_heading = direction


func _complete_scan() -> void:
	_scan_age = -1.0
	var nearby := _fleet.scan_neighbours()
	_log.event("story.scan", {"star": _fleet.star, "nearby": nearby})


func _start_journey() -> void:
	if _scan_age >= 0.0:
		_complete_scan()
	_destination = _focus
	phase = Phase.JOURNEY
	release_input()
	_map.hide()
	_turn_caption = false
	_journey.begin(_fleet.lances_left, _fleet.chart.stars[_fleet.star], _fleet.chart.stars[_destination])
	show_captions(_show_text)
	_show_speed()
	_log.event("story.journey", {"from": _fleet.star, "to": _destination})


func _show_speed() -> void:
	_speed.text = "%.2f c" % _journey.speed()


func _arrive(skipped: bool) -> void:
	release_input()
	var returning := _destination in _fleet.visited
	_fleet.arrive(_destination, StoryJourney.months_at(StoryJourney.SECONDS))
	var star := _fleet.chart.stars[_fleet.star]
	var mission := _fleet.pending_mission()
	_log.event("story.arrival", {"star": _fleet.star, "title": star.title, "mission": mission,
		"months_aboard": _fleet.months_aboard, "skipped": skipped})
	if mission >= 0:
		mission_requested.emit(mission)
		return
	phase = Phase.PLACE
	_journey.hide()
	_places.visit(_fleet.star, star, StarChart.GARDEN in _fleet.completed)
	_lines.assign([star.revisited] if returning else star.arrival)
	if not _fleet.kid_rescued:
		for i in range(_lines.size() - 1, -1, -1):
			if _lines[i].speaker == MissionLines.Speaker.KID:
				_lines.remove_at(i)
	_line = 0
	_show_place_line()
	backdrop_changed.emit(backdrop())
	show_captions(_show_text)


func _show_place_line() -> void:
	var place := _fleet.chart.stars[_fleet.star]
	var line := _lines[_line]
	_view_title.text = "%s   ·   %s" % [place.title, MissionLines.NAMES[line.speaker]]
	_view_line.text = line.text
	match line.speaker:
		MissionLines.Speaker.OPS: _view_portrait.texture = OPS_FACE
		MissionLines.Speaker.KID: _view_portrait.texture = KID_FACE
		_: _view_portrait.texture = NAV_FACE
	var action := "Next" if _line + 1 < _lines.size() else "Chart"
	_view_hint.text = "A / Space / Enter   %s          Back / Tab   Options" % action
