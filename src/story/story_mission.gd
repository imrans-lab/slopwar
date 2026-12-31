@abstract
class_name StoryMission
extends Node3D
## Captions and input shared by the campaign's two encounters.

signal fight_requested
signal returned(continue_story: bool, lances_left: int, kid_rescued: bool)

enum Stage { OPENING, CALL, FIGHT, ENDING, LEAVING }

const TITLES: Array[String] = ["The bad jump", "The prize garden"]
const LINE_SECONDS := 1.8
const LETTER_SECONDS := 0.04
const HOLD_SECONDS := 0.65
const CUES: Dictionary[StringName, AudioStream] = {
	&"jump": preload("res://assets/generated/story_jump.wav"),
	&"contact": preload("res://assets/generated/story_contact.wav"),
	&"comm_open": preload("res://assets/generated/story_comm_open.wav"),
	&"comm_close": preload("res://assets/generated/story_comm_close.wav"),
	&"eject": preload("res://assets/generated/story_eject.wav"),
	&"drill": preload("res://assets/generated/story_drill.wav"),
	&"squelch": preload("res://assets/generated/story_squelch.wav"),
}

@export var mission_number := 1
@export var enemy_kind := ShipProfile.Kind.BASTION
@export var enemy_level := RobotProfile.Level.EASY
@export var portraits: MissionPortraits

var stage := Stage.OPENING
var campaign: CampaignProgress
var violet_opponent := false
var _log: SessionLog
var _lines: Array[MissionLines.Line] = []
var _line := 0
var _after_lines: Callable
var _line_age := 0.0
var _stage_age := 0.0
var _held := -1.0
var _exchange := 0
var _choice := 0
var _choices: Array[String] = []
var _captions_allowed := true
var _waiting_for_guard := false

@onready var _fleet: StoryFleet = $Fleet
@onready var _sound: AudioStreamPlayer = $Sound
@onready var _overlay: CanvasLayer = $Captions
@onready var _portrait: TextureRect = $Captions/Plate/Portrait
@onready var _speaker: Label = $Captions/Plate/Speaker
@onready var _dialogue: Label = $Captions/Plate/Dialogue
@onready var _hint: Label = $Captions/Plate/Hint
@onready var _options: RichTextLabel = $Captions/Plate/Options


func begin(session_log: SessionLog, lances: int, kid: bool) -> void:
	_log = session_log
	campaign = CampaignProgress.new(lances, kid)
	_fleet.form(lances)
	_log_scene("opening")
	_open()
	_update_caption_visibility()


func hulls() -> Array[ShipProfile.Kind]:
	return [ShipProfile.Kind.LANCE, enemy_kind]


func opponent_level() -> RobotProfile.Level:
	return enemy_level


@abstract func conclude(winner: int, timed_out: bool) -> void


@abstract func _open() -> void


@abstract func _animate(delta: float) -> void


@abstract func _call() -> void


@abstract func _fight() -> void


@abstract func _reply(exchange: int, choice: int) -> void


func is_scene() -> bool:
	return stage != Stage.FIGHT


func show_captions(enabled: bool) -> void:
	_captions_allowed = enabled
	_update_caption_visibility()


func _update_caption_visibility() -> void:
	var arriving := stage == Stage.OPENING and _lines.is_empty()
	_overlay.visible = _captions_allowed and is_scene() and stage != Stage.LEAVING and not arriving


func release_input() -> void:
	_held = -1.0


func handle(event: InputEvent, direction: Vector2i) -> bool:
	if not _choices.is_empty() and direction.y != 0:
		_choice = posmod(_choice + direction.y, _choices.size())
		_show_choices()
		return true
	var key := event as InputEventKey
	var button := event as InputEventJoypadButton
	if button != null and button.button_index == JOY_BUTTON_START:
		if button.pressed:
			_skip()
		return true
	var advance_key := key != null and key.physical_keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]
	var advance_button := button != null and button.button_index == JOY_BUTTON_A
	if not advance_key and not advance_button:
		return false
	if event.is_echo():
		return true
	if event.is_pressed():
		_held = 0.0
	elif _held >= 0.0:
		release_input()
		if not _choices.is_empty():
			_choose()
		else:
			_advance()
	return true


func _process(delta: float) -> void:
	if stage == Stage.FIGHT:
		return
	_stage_age += delta
	if _held >= 0.0:
		_held += delta
		if _held >= HOLD_SECONDS:
			_skip()
			return
	_fleet.advance(delta)
	if stage == Stage.LEAVING and not _fleet.moving():
		_call()
		return
	if _waiting_for_guard and not _fleet.moving():
		_after_lines.call()
		return
	var reading := stage == Stage.OPENING and not _lines.is_empty()
	_animate(delta)
	if reading:
		_line_age += delta
		if _held < 0.0 and _line_age >= LINE_SECONDS + LETTER_SECONDS * _dialogue.text.length():
			_advance()


func _read(lines: Array[MissionLines.Line], after: Callable) -> void:
	_lines = lines
	_after_lines = after
	_line = 0
	_choices.clear()
	_options.hide()
	_show_line()
	_update_caption_visibility()


func _advance() -> void:
	if _lines.is_empty() or stage == Stage.LEAVING:
		return
	if _line + 1 < _lines.size():
		_line += 1
		_show_line()
	elif stage == Stage.ENDING and _fleet.moving() and not _waiting_for_guard:
		_waiting_for_guard = true
		_hint.text = "A / Space: continue     Hold / Start: skip"
	else:
		_after_lines.call()


func _show_line() -> void:
	_line_age = 0.0
	var line := _lines[_line]
	_speaker.text = MissionLines.NAMES[line.speaker]
	_dialogue.text = line.text
	_dialogue.show()
	_portrait.texture = null if line.speaker == MissionLines.Speaker.PILOT else portraits.face_for(line.speaker, line.face)
	_hint.text = "A / Space: next     Hold / Start: skip"
	_play(line.cue)


func _offer(choices: Array[String]) -> void:
	_choices = choices
	_choice = 0
	_show_choices()


func _show_choices() -> void:
	_speaker.text = "Lance One"
	_portrait.texture = null
	_dialogue.hide()
	_hint.text = "↑ / ↓: choose     A / Space: reply     Hold / Start: skip"
	var lines: Array[String] = []
	for index in _choices.size():
		var label := "%s — %s" % [MissionLines.TONES[index], _choices[index]]
		lines.append("[color=#ffd18a]› %s[/color]" % label if index == _choice else "   " + label)
	_options.text = "\n".join(lines)
	_options.show()


func _choose() -> void:
	_log.event("story.choice", {"mission": mission_number, "exchange": _exchange + 1, "tone": MissionLines.TONES[_choice]})
	_exchange += 1
	_reply(_exchange - 1, _choice)


func _skip() -> void:
	release_input()
	_log.event("story.skip", {"mission": mission_number, "scene": ["opening", "call", "fight", "ending", "leaving"][stage]})
	match stage:
		Stage.OPENING, Stage.LEAVING:
			_fleet.finish_leaving()
			_call()
		Stage.CALL: _fight()
		Stage.ENDING: _after_lines.call()


func _depart() -> void:
	stage = Stage.LEAVING
	_update_caption_visibility()
	_fleet.leave()
	_log_scene("leaving")


func _request_fight() -> void:
	stage = Stage.FIGHT
	_overlay.hide()
	_play(&"comm_close")
	_log_scene("fight")
	fight_requested.emit()


func _read_ending(lines: Array[MissionLines.Line], continue_story: bool) -> void:
	_log_scene("ending")
	_read(lines, func() -> void: returned.emit(continue_story, campaign.lances_left, campaign.kid_rescued))


func _log_scene(scene: String) -> void:
	_log.event("story.scene", {"mission": mission_number, "scene": scene})


func _play(cue: StringName) -> void:
	if CUES.has(cue):
		_sound.stream = CUES[cue]
		_sound.play()
