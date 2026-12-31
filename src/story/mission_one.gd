class_name MissionOne
extends StoryMission
## The Slow Harvest’s bad jump, one encounter and its aftermath.

var _arrival := ShipState.JumpState.new()
var _fleeing := false

@onready var _camera: Camera3D = $Camera
@onready var _meeting: Node3D = $Meeting
@onready var _contact: Node3D = $Meeting/Bastion
@onready var _blip: Label3D = $ScannerContact
@onready var _jump: HyperspaceJump = $Jump


func _open() -> void:
	_arrival.phase = ShipState.JumpState.Phase.EXIT_OPEN
	_jump.show_at(_fleet, Vector3.ZERO, Vector3.RIGHT, _arrival)
	_camera.make_current()
	_play(&"jump")


func _animate(delta: float) -> void:
	if _fleet.visible:
		_fleet.miner.turn_drills(delta)
	match stage:
		Stage.OPENING:
			_camera.position.x = lerpf(-3.0, 2.0, smoothstep(0.0, 40.0, _stage_age))
			_arrival.advance(delta * 0.55)
			_jump.show_at(_fleet, Vector3.ZERO, Vector3.RIGHT, _arrival)
			if _lines.is_empty() and not _arrival.is_busy() and _arrival.time - _arrival.shut_at >= HyperspaceJump.SNAP:
				_read(MissionLines.opening(), _depart)
		Stage.CALL:
			_camera.position.x = lerpf(-2.0, 0.0, smoothstep(0.0, 2.0, _stage_age))
		Stage.ENDING:
			if _fleeing:
				_contact.position.x += 7.0 * delta


func _show_line() -> void:
	super._show_line()
	if _lines[_line].cue == &"contact":
		_blip.show()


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
	_log_scene("call")
	_read(MissionLines.first_contact(), _offer_choice)


func _offer_choice() -> void:
	_offer(MissionLines.choices(_exchange))


func _reply(exchange: int, choice: int) -> void:
	_read(MissionLines.reply(exchange, choice), _offer_choice if exchange == 0 else _warn)


func _warn() -> void:
	_read(MissionLines.warning(), _fight)


func _fight() -> void:
	_fleet.hide()
	_meeting.hide()
	_request_fight()


func conclude(winner: int, timed_out: bool) -> void:
	stage = Stage.ENDING
	_stage_age = 0.0
	var outcome := MissionLines.Ending.RESCUE if winner == 0 else MissionLines.Ending.ESCAPED
	if winner < 0:
		outcome = MissionLines.Ending.TIME if timed_out else MissionLines.Ending.BOTH
	var lost := campaign.finish_first_fight(winner, timed_out)
	_fleeing = outcome == MissionLines.Ending.ESCAPED or outcome == MissionLines.Ending.TIME
	_fleet.show()
	_fleet.come_home(enemy_kind, lost, campaign.kid_rescued)
	($Meeting/Lance as Node3D).hide()
	_meeting.visible = _fleeing
	_contact.position = Vector3(12.0, 0.0, -8.0)  # Clear of the miner and the pods.
	_contact.rotation.y = -PI / 2.0
	_camera.position = Vector3(1.0, 49.0, 0.0)
	_camera.make_current()
	_log.event("story.result", {"mission": mission_number, "result": ["win", "loss", "time", "both_destroyed"][outcome],
		"lances": campaign.lances_left, "kid": campaign.kid_rescued})
	_read_ending(MissionLines.ending(outcome), true)
