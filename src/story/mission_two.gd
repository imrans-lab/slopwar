class_name MissionTwo
extends StoryMission
## The prize garden, its rival gardeners, and exactly one fight.

const WATER := preload("res://src/story/fountain_water.gdshader")
const DRILL_SITE := Vector3(-4.95, 2.42, 1.7)
const DRILL_TIP := Vector3(0, 0.1, -14.0)
const GARDEN_SCALE := 0.56
const TURN_RATE := TAU / 90.0

var _conversation := GardenConversation.new()
var _drilling := false
var _tracking_drill := false
var _drill_from := Vector3.ZERO
var _drill_at := 0.0
var _drill_age := 0.0
var _withdraw := 0.0
var _spin := 0.0
var _garden_size := GARDEN_SCALE
var _axis := Vector3(.20, .96, .22).normalized()
var _water_age := 0.0
var _drops: Array[MeshInstance3D] = []

@onready var _camera: Camera3D = $Camera
@onready var _garden: Node3D = $Garden
@onready var _cover: Node3D = _garden.find_child("undrilled", true, false) as Node3D
@onready var _wide_bottom: Node3D = _garden.find_child("widened_bottom", true, false) as Node3D
@onready var _wide_edge: Node3D = _garden.find_child("widened_edge", true, false) as Node3D
@onready var _lance: Node3D = $Meeting/Lance
@onready var _gardener: Node3D = $Meeting/Gardener
@onready var _rival: Node3D = $Meeting/Rival


func _open() -> void:
	var fountain := _garden.find_child("fountain", true, false) as Node3D
	var water := ShaderMaterial.new()
	water.shader = WATER
	for globe: MeshInstance3D in fountain.get_children():
		globe.material_override = water
		globe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_drops.append(globe)
	_wide_bottom.hide()
	_wide_edge.hide()
	_camera.make_current()
	HullSkin.dress(_rival)
	Ship.tint_violet_manta(_rival)
	_read(MissionTwoLines.opening(campaign.kid_rescued), _depart)


func _animate(delta: float) -> void:
	_spin = fmod(_spin + delta * TURN_RATE, TAU)
	_garden.basis = Basis(_axis, _spin).scaled(Vector3.ONE * _garden_size)
	_water_age = fmod(_water_age + delta * .42, 1.0)
	for i in _drops.size():
		var time := fmod(_water_age + float(i) / _drops.size(), 1.0)
		var rise := 4.0 * time * (1.0 - time)
		var sway := sin(TAU * time)
		_drops[i].position = Vector3(2.82 * rise - .81 * sway, 6.15 * rise, -1.78 * rise + 1.10 * sway)
		var wobble := .13 * sin(4.0 * TAU * time)
		_drops[i].scale = Vector3(1.0 + wobble, 1.0 - wobble, 1.0 + wobble) * (1.5 * maxf(.01, smoothstep(.0, .24, rise)))
	if _fleet.visible:
		_fleet.miner.turn_drills(delta, 3.0 if _drilling else .75)
	if _tracking_drill:
		_track_drill(delta)


func _track_drill(delta: float) -> void:
	_drill_age += delta
	if not _drilling:
		_withdraw += delta
	var contact := _garden.to_global(DRILL_SITE)
	_fleet.rotation.y = _spin - _drill_at
	var tip := _fleet.basis * (_fleet.miner.transform * DRILL_TIP)
	var back := _fleet.basis.x * (3.4 * smoothstep(0.0, 1.2, _withdraw))
	var approached := smoothstep(0.0, 1.15, _drill_age)
	_fleet.position = _drill_from.lerp(contact - tip - back, approached)
	_camera.position.z = lerpf(-.4, 2.2, approached)
	if _withdraw >= 1.2:
		_tracking_drill = false


func _show_line() -> void:
	super._show_line()
	match _lines[_line].cue:
		&"drill":
			_drilling = true
			_tracking_drill = true
			_drill_at = _spin
			_drill_from = _fleet.position
			_fleet.miner.rotation.x = -.04
		&"squelch":
			_drilling = false
			_cover.hide()
		&"contact":
			if stage == Stage.OPENING:
				_gardener.show()
			elif violet_opponent:
				_rival.show()


func opponent_level() -> RobotProfile.Level:
	return RobotProfile.Level.HARD if violet_opponent else super.opponent_level()


func _call() -> void:
	stage = Stage.CALL
	_stage_age = 0.0
	_drilling = false
	_tracking_drill = false
	_fleet.hide()
	_cover.hide()
	_lance.show()
	_gardener.position = Vector3(1.1, .1, -2.4)
	_gardener.show()
	_camera.position = Vector3(1.4, 45.0, -.6)
	_log_scene("call")
	_read(MissionTwoLines.first_contact(campaign.kid_rescued), _question)


func _question() -> void:
	_offer(MissionTwoLines.choices(_exchange))


func _reply(exchange: int, choice: int) -> void:
	_conversation.hear(exchange, choice)
	var last := exchange == GardenConversation.RIGHT.size() - 1
	_read(MissionTwoLines.reply(exchange, choice), _resolve_conversation if last else _question)


func _resolve_conversation() -> void:
	violet_opponent = _conversation.won_over()
	_read(MissionTwoLines.before_fight(violet_opponent), _fight)


func _fight() -> void:
	violet_opponent = _conversation.won_over()
	_log.event("story.opponent", {"mission": mission_number, "opponent": "rival" if violet_opponent else "gardener",
		"right": _conversation.right, "kid": campaign.kid_rescued})
	hide()
	_request_fight()


func conclude(winner: int, timed_out: bool) -> void:
	stage = Stage.ENDING
	_stage_age = 0.0
	var lance_lost := campaign.finish_fight(winner, timed_out)
	var opponent_lost := winner != 1 and not timed_out
	_fleet.show()
	_fleet.position = Vector3(-9.0, 0.0, -2.0)
	_fleet.rotation = Vector3.ZERO
	_camera.position = Vector3(.4, 52.0, -.3)
	_lance.hide()
	_gardener.position = Vector3(19.2, 0, -9.4)
	_gardener.visible = violet_opponent or not opponent_lost
	_rival.visible = violet_opponent and not opponent_lost
	_fleet.come_home(enemy_kind, lance_lost, opponent_lost)
	_garden_size = .50
	_garden.position = Vector3(11.8, 0, -3.0 - 2.85 * _fleet.tow_side)
	if violet_opponent and winner == 1:
		_wide_bottom.show()
		_wide_edge.show()
	elif not violet_opponent and winner == 0:
		_cover.show()
	show()
	_camera.make_current()
	var result := "time" if timed_out else ("both_destroyed" if winner < 0 else ("win" if winner == 0 else "loss"))
	_log.event("story.result", {"mission": mission_number, "result": result, "lances": campaign.lances_left,
		"opponent": "rival" if violet_opponent else "gardener", "kid": campaign.kid_rescued})
	_read_ending(MissionTwoLines.ending(violet_opponent, winner, timed_out, campaign.lances_left), false)
