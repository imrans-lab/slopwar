class_name MissionOne
extends Node3D
## The Slow Harvest’s bad jump, one encounter and its aftermath.

signal fight_requested
signal returned

enum Stage { OPENING, CALL, FIGHT, ENDING }

const HULLS: Array[ShipProfile.Kind] = [ShipProfile.Kind.LANCE, ShipProfile.Kind.BASTION]
const MAP := Field.Map.DEEP_SPACE
const LINE_SECONDS := 1.8  ## Every opening line stays this long, and longer lines stay longer.
const LETTER_SECONDS := 0.04
const HOLD_SECONDS := 0.65
const AUGER_SPEED := 0.75  ## Radians per second.
const CUES: Dictionary[StringName, AudioStream] = {
	&"jump": preload("res://assets/generated/story_jump.wav"),
	&"contact": preload("res://assets/generated/story_contact.wav"),
	&"comm_open": preload("res://assets/generated/story_comm_open.wav"),
	&"comm_close": preload("res://assets/generated/story_comm_close.wav"),
	&"eject": preload("res://assets/generated/story_eject.wav"),
}

@export var portraits: MissionPortraits

var stage := Stage.OPENING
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
var _arrival := ShipState.JumpState.new()
var _fleeing := false
var _captions_allowed := true

@onready var _camera: Camera3D = $Camera
@onready var _fleet: Node3D = $Fleet
@onready var _upper_auger: Node3D = $Fleet/SlowHarvest/SlowHarvestModel/slow_harvest/auger_upper
@onready var _lower_auger: Node3D = $Fleet/SlowHarvest/SlowHarvestModel/slow_harvest/auger_lower
@onready var _meeting: Node3D = $Meeting
@onready var _contact: Node3D = $Meeting/Bastion
@onready var _blip: Label3D = $ScannerContact
@onready var _pods: Array[Node3D] = [$PodA, $PodB]
@onready var _jump: HyperspaceJump = $Jump
@onready var _sound: AudioStreamPlayer = $Sound
@onready var _overlay: CanvasLayer = $Captions
@onready var _portrait: TextureRect = $Captions/Plate/Portrait
@onready var _speaker: Label = $Captions/Plate/Speaker
@onready var _dialogue: Label = $Captions/Plate/Dialogue
@onready var _hint: Label = $Captions/Plate/Hint
@onready var _options: RichTextLabel = $Captions/Plate/Options


func begin(session_log: SessionLog) -> void:
	_log = session_log
	_arrival.phase = ShipState.JumpState.Phase.EXIT_OPEN
	_jump.show_at(_fleet, Vector3.ZERO, Vector3.RIGHT, _arrival)
	_camera.make_current()
	_play(&"jump")
	_log.event("story.scene", {"scene": "opening"})
	_update_caption_visibility()


func is_scene() -> bool:
	return stage != Stage.FIGHT


func show_captions(enabled: bool) -> void:
	_captions_allowed = enabled
	_update_caption_visibility()


func _update_caption_visibility() -> void:
	var arriving := stage == Stage.OPENING and _lines.is_empty()
	_overlay.visible = _captions_allowed and is_scene() and not arriving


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
	if _fleet.visible:
		_upper_auger.rotate_object_local(Vector3.BACK, AUGER_SPEED * delta)
		_lower_auger.rotate_object_local(Vector3.BACK, -AUGER_SPEED * delta)
	_stage_age += delta
	if _held >= 0.0:
		_held += delta
		if _held >= HOLD_SECONDS:
			_skip()
			return
	match stage:
		Stage.OPENING:
			_camera.position.x = lerpf(-3.0, 2.0, smoothstep(0.0, 40.0, _stage_age))
			_arrival.advance(delta * 0.55)
			_jump.show_at(_fleet, Vector3.ZERO, Vector3.RIGHT, _arrival)
			if _lines.is_empty():
				if not _arrival.is_busy() and _arrival.time - _arrival.shut_at >= HyperspaceJump.SNAP:
					_read(MissionLines.opening(), _call)
				return
			_line_age += delta
			if _held < 0.0 and _line_age >= LINE_SECONDS + LETTER_SECONDS * _dialogue.text.length():
				_advance()
		Stage.CALL:
			_camera.position.x = lerpf(-2.0, 0.0, smoothstep(0.0, 2.0, _stage_age))
		Stage.ENDING:
			for pod in _pods:
				pod.position.x = maxf(5.0, pod.position.x - 2.0 * delta)
			if _fleeing:
				_contact.position.x += 7.0 * delta


func _read(lines: Array[MissionLines.Line], after: Callable) -> void:
	_lines = lines
	_after_lines = after
	_line = 0
	_choices.clear()
	_options.hide()
	_show_line()
	_update_caption_visibility()


func _advance() -> void:
	if _lines.is_empty():
		return
	_line += 1
	if _line < _lines.size():
		_show_line()
	else:
		_after_lines.call()


func _show_line() -> void:
	_line_age = 0.0
	var line := _lines[_line]
	_speaker.text = MissionLines.NAMES[line.speaker]
	_dialogue.text = line.text
	_dialogue.show()
	_portrait.texture = _face(line)
	_hint.text = "A / Space: next     Hold / Start: skip"
	_play(line.cue)
	if line.cue == &"contact":
		_blip.show()


func _face(line: MissionLines.Line) -> Texture2D:
	match line.speaker:
		MissionLines.Speaker.OPS: return portraits.faces[int(line.face == MissionLines.Face.ALARMED)]
		MissionLines.Speaker.NAV: return portraits.faces[2 + int(line.face == MissionLines.Face.ALARMED)]
		MissionLines.Speaker.FUGITIVE: return portraits.faces[3 + line.face]
	return null


func _call() -> void:
	stage = Stage.CALL
	_stage_age = 0.0
	_jump.hide()
	_blip.hide()
	_fleet.hide()
	_meeting.show()
	($Meeting/Lance as Node3D).show()
	_contact.show()
	_camera.position = Vector3(-2.0, 34.0, 0.0)
	_log.event("story.scene", {"scene": "call"})
	_read(MissionLines.first_contact(), _offer_choice)


func _offer_choice() -> void:
	_choices = MissionLines.choices(_exchange)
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
	_log.event("story.choice", {"exchange": _exchange + 1, "tone": MissionLines.TONES[_choice]})
	var lines := MissionLines.reply(_exchange, _choice)
	_exchange += 1
	_read(lines, _offer_choice if _exchange == 1 else _warn)


func _warn() -> void:
	_read(MissionLines.warning(), _fight)


func _skip() -> void:
	release_input()
	_log.event("story.skip", {"scene": ["opening", "call", "fight", "ending"][stage]})
	match stage:
		Stage.OPENING: _call()
		Stage.CALL: _fight()
		Stage.ENDING: returned.emit()


func _fight() -> void:
	stage = Stage.FIGHT
	_fleet.hide()
	_meeting.hide()
	_overlay.hide()
	_play(&"comm_close")
	_log.event("story.scene", {"scene": "fight"})
	fight_requested.emit()


func conclude(winner: int, timed_out: bool) -> void:
	stage = Stage.ENDING
	_stage_age = 0.0
	var outcome := MissionLines.Ending.RESCUE if winner == 0 else MissionLines.Ending.ESCAPED
	if winner < 0:
		outcome = MissionLines.Ending.TIME if timed_out else MissionLines.Ending.BOTH
	var lost := outcome == MissionLines.Ending.ESCAPED or outcome == MissionLines.Ending.BOTH
	_fleeing = outcome == MissionLines.Ending.ESCAPED or outcome == MissionLines.Ending.TIME
	($Fleet/EscortOne as Node3D).visible = not lost
	_fleet.show()
	($Meeting/Lance as Node3D).hide()
	_meeting.visible = _fleeing
	_contact.position = Vector3(12.0, 0.0, -8.0)  # Clear of the miner and the pods.
	_contact.rotation.y = -PI / 2.0
	_pods[0].visible = lost
	_pods[1].visible = outcome == MissionLines.Ending.RESCUE or outcome == MissionLines.Ending.BOTH
	if outcome == MissionLines.Ending.RESCUE:
		_pods[1].position = _pods[0].position
	_camera.position = Vector3(1.0, 49.0, 0.0)
	_camera.make_current()
	_log.event("story.result", {"result": ["win", "loss", "time", "both_destroyed"][outcome],
		"lances": 3 if lost else 4})
	_log.event("story.scene", {"scene": "ending"})
	_read(MissionLines.ending(outcome), func() -> void: returned.emit())


func _play(cue: StringName) -> void:
	if CUES.has(cue):
		_sound.stream = CUES[cue]
		_sound.play()
