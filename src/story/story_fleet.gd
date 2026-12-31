class_name StoryFleet
extends Node3D
## Poses the miner and its escorts around the conversations, without affecting the duel.

enum Motion { STILL, LEAVING, FETCHING, APPROACH, TRANSFER, GUARD }

const LEAVE_SECONDS := 2.0
const APPROACH_SECONDS := 2.6
const TRANSFER_SECONDS := 1.6
const HANDOFF_CLEARANCE := 3.2
const GUARD_SECONDS := 1.6
const EXIT_X := 38.0
const FORWARD := -PI / 2.0
const BACKWARD := PI / 2.0

var _homes: Array[Vector3] = []
var _drives: Array[Node3D] = []
var _plumes: Array[MeshInstance3D] = []
var _towed: Array[Node3D] = []
var _pilot := 0
var _tow := 0
var _motion := Motion.STILL
var _clock := 0.0
var tow_side := 1.0

@onready var miner: SlowHarvest = $SlowHarvest
@onready var _escorts: Array[Node3D] = [$LanceOne, $LanceTwo, $LanceThree, $LanceFour]
@onready var _pods: Array[Node3D] = [$ElvenPod, $BastionPod, $PlantPod]
@onready var _beams: Array[MeshInstance3D] = [$Tractor, $SecondTractor]
@onready var _hum: AudioStreamPlayer = $TractorHum


func _ready() -> void:
	for ship in _escorts:
		_homes.append(ship.position)
		_drives.append(ship.find_child("drive", true, false) as Node3D)


func form(lances: int) -> void:
	_pilot = _escorts.size() - lances
	for i in _escorts.size():
		_escorts[i].position = _homes[i]
		_escorts[i].rotation.y = FORWARD
		_escorts[i].visible = i >= _pilot
		_drives[i].hide()


func add_escort_plumes(mesh: Mesh) -> void:
	var plane := Basis(Vector3.UP, PI / 2.0) * Basis(Vector3.RIGHT, -PI / 2.0)
	for escort in _escorts:
		var plume := MeshInstance3D.new()
		plume.mesh = mesh
		plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Lance models point down local -Z. The emitter is just aft of the crescent.
		plume.transform = Transform3D(plane.scaled(Vector3(.90, .84, 1.0)), Vector3(0, .55, 13.25))
		escort.add_child(plume)
		_plumes.append(plume)


func show_drives(lit: bool) -> void:
	miner.show_drive(lit)
	for drive in _drives:
		drive.visible = lit
	for plume in _plumes:
		plume.visible = lit


func leave() -> void:
	if _pilot >= _escorts.size():
		return
	_motion = Motion.LEAVING
	_clock = 0.0
	_drives[_pilot].show()


func finish_leaving() -> void:
	if _pilot < _escorts.size():
		_escorts[_pilot].hide()
		_drives[_pilot].hide()
	_motion = Motion.STILL


func come_home(enemy: ShipProfile.Kind, player_lost: bool, enemy_lost: bool) -> void:
	_tow = _pilot + int(player_lost)
	tow_side = signf(_homes[_tow].z) if _tow < _homes.size() else 1.0
	if player_lost:
		_towed.append(_pods[ShipProfile.Kind.LANCE])
	if enemy_lost:
		_towed.append(_pods[enemy])
	if _tow >= _escorts.size():
		if not _towed.is_empty():
			_show_pods()
			_next(Motion.TRANSFER)
	elif player_lost:
		_drives[_tow].show()
		_next(Motion.FETCHING)
	else:
		_start_approach()


func _start_approach() -> void:
	_move_escort(Vector3(EXIT_X, 0.0, tow_side * 4.1), BACKWARD)
	_escorts[_tow].show()
	_drives[_tow].show()
	_show_pods()
	_next(Motion.APPROACH)


func _show_pods() -> void:
	for pod in _towed:
		pod.position = Vector3(EXIT_X + 1.0, .25, tow_side * 4.1)
		pod.show()



func moving() -> bool:
	return _motion != Motion.STILL


func advance(delta: float) -> void:
	_clock += delta
	match _motion:
		Motion.LEAVING:
			if _fly_out(_pilot):
				finish_leaving()
		Motion.FETCHING:
			if _fly_out(_tow):
				_start_approach()
		Motion.APPROACH:
			var part := minf(_clock / APPROACH_SECONDS, 1.0)
			var at := _approach()
			at.x = lerpf(EXIT_X, at.x, 1.0 - (1.0 - part) ** 2.0)
			_move_escort(at, BACKWARD)
			_place_tow(at)
			if part == 1.0:
				_drives[_tow].hide()
				_next(Motion.TRANSFER if not _towed.is_empty() else Motion.GUARD)
		Motion.TRANSFER:
			var part := minf(_clock / TRANSFER_SECONDS, 1.0)
			var along := smoothstep(0.0, 1.0, part)
			var hold := Vector3(-1.3, .30, tow_side * 2.05)
			var from := _approach() if _tow < _escorts.size() else Vector3(13.6, 0.0, tow_side * 4.1)
			for i in _towed.size():
				var pod := _towed[i]
				var berth := hold + Vector3(.75 * i, 0.0, 0.0)
				pod.position = _behind(from, i).lerp(berth, along)
				if _tow < _escorts.size():
					pod.position.z += tow_side * HANDOFF_CLEARANCE * sin(PI * along)
				pod.rotation.y = BACKWARD
				_link(i, berth, pod.position)
			if part == 1.0:
				_release_pods()
				_next(Motion.GUARD if _tow < _escorts.size() else Motion.STILL)
		Motion.GUARD:
			var part := minf(_clock / GUARD_SECONDS, 1.0)
			var arc := smoothstep(0.0, 1.0, part)
			var at := _approach().lerp(_homes[_tow], arc)
			at.z += tow_side * sin(PI * arc) * .7
			_move_escort(at, lerpf(BACKWARD, FORWARD, arc))
			if part == 1.0:
				_next(Motion.STILL)


func _fly_out(seat: int) -> bool:
	var from := _homes[seat]
	var part := minf(_clock / LEAVE_SECONDS, 1.0)
	_escorts[seat].position.x = lerpf(from.x, EXIT_X, part * part)
	return part == 1.0


func _approach() -> Vector3:
	return Vector3(7.5, 0.0, tow_side * 4.1)


func _behind(at: Vector3, i: int) -> Vector3:
	return at + Vector3(3.05 + 1.18 * i, .29, tow_side * (.24 + .65 * i))


func _move_escort(at: Vector3, yaw: float) -> void:
	_escorts[_tow].position = at
	_escorts[_tow].rotation.y = yaw


func _next(motion: Motion) -> void:
	_motion = motion
	_clock = 0.0


func _place_tow(at: Vector3) -> void:
	for i in _towed.size():
		var pod := _towed[i]
		pod.position = _behind(at, i)
		pod.rotation.y = BACKWARD
		_link(i, at + Vector3(1.0, .25, 0.0), pod.position)


func _link(i: int, from: Vector3, to: Vector3) -> void:
	var beam := _beams[i]
	var line := to - from
	beam.visible = line.length_squared() > .04
	if beam.visible:
		beam.position = from.lerp(to, .5)
		beam.basis = Basis.looking_at(line) * Basis.from_scale(Vector3(1.65, 1.0, line.length()))
	if not _hum.playing:
		_hum.play()


func _release_pods() -> void:
	for pod in _towed:
		pod.hide()
	for beam in _beams:
		beam.hide()
	_hum.stop()
