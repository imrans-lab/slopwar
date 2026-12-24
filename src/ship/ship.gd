class_name Ship
extends Node3D
## One ship: its flight, weapons, shield, energy and looks.
## Costs, damage, recharge and the alarm level follow the manual of the 1985 Spacewar.
## A ship acts on its own clock, so everything it does slows down near the black hole.

signal fired_missile
signal sounded(label: String)
signal logged(kind: String, fields: Dictionary)
signal left_hyperspace  ## The duel must now choose where the ship comes out.

const SCALE := 0.2
const NOSE := 1.4  ## Distance from the middle to the tip.
const FULL_POOL := 64.0
const START_SHIELD := 32.0
const START_ENERGY := 48.0
const LOW_SHIELD := 16.0
const RECHARGE := 0.5  ## Energy per second.
const TRANSFER := 10.0  ## Units moved per second.
const TURN_RATE := 3.2  ## Radians per second.
const THRUST := 4.0
const THRUST_COST := 2.0  ## Energy per second.
const SHOT_COST := 1.0
const JUMP_COST := 8.0
const MISSILE_RELOAD := 0.4
const BEAM_RELOAD := 1.0
const BEAM_DAMAGE := 2.0
const BEAM_TIME := 0.5  ## Distant time, because light is not slowed.
const BEAM_RANGE := 45.0
const BUBBLE_TIME := 0.7
const ALARM_GAP := 1.3
const URGENT_GAP := 0.8  ## At zero shield, when the next hit is fatal.

@export var model: PackedScene
@export var letter := "a"  ## Picks this ship's own alarm and explosion sounds.
@export var strobe_colour := Color.WHITE
@export var debris_colour := Color.GRAY
@export var glow_colour := Color.WHITE

var field: Field
var body: GravityWell.Body
var shield := START_SHIELD
var energy := START_ENERGY
var facing := 0.0
var transferring := 0  ## 1 while energy feeds the shield, -1 the other way.
var is_dead := false
var is_falling := false
var lost_to := ""
var jump := HyperspaceJump.new()
var _flames: Node3D
var _thrusting := false
var _jump_held := false
var _missile_at := 0.5
var _beam_at := 0.0
var _alarm_at := 0.0
var _alarms_left := 0  ## A few alarms per scare, so nobody learns to ignore them.
var _was_low := false
var _beam_left := 0.0
var _beam_landed := false
var _bubble_left := 0.0
var _fallen := 0.0

@onready var _hull: Node3D = $Hull
@onready var _strobe: OmniLight3D = $Hull/Strobe
@onready var _beam: MeshInstance3D = $Beam
@onready var _bubble: MeshInstance3D = $Bubble


func _ready() -> void:
	var look := model.instantiate() as Node3D
	_hull.add_child(look)
	_flames = look.find_child("drive", true, false)
	_strobe.light_color = strobe_colour
	add_child(jump)
	jump.setup(look)
	visible = false


func launch(space: Field, at: Vector2, velocity: Vector2) -> void:
	field = space
	body = GravityWell.Body.new(at, velocity)
	facing = velocity.angle()
	visible = true


func nose() -> Vector2:
	return Vector2.from_angle(facing)


func is_here() -> bool:
	return not is_dead and not jump.is_untouchable()


## True while gravity and momentum still move it.
func is_moving() -> bool:
	return is_falling or (not is_dead and not jump.is_away())


## A checksum row mixes the ship's numeric state and flags.
func log_state() -> Array:
	return [body.position.x, body.position.y, body.velocity.x, body.velocity.y, body.clock,
		facing, shield, energy, transferring, is_dead, is_falling, jump.phase, _jump_held,
		_missile_at, _beam_at, _beam_left, _beam_landed]


func fly(orders: Orders, delta: float) -> void:
	var own := delta * (1.0 if jump.is_away() else field.well.rate(body.position))
	_beam_left -= delta
	_bubble_left -= delta
	_thrusting = false
	energy = minf(energy + RECHARGE * own, FULL_POOL)
	_transfer(orders.transfer, own)
	_warn()
	if jump.advance(delta):
		left_hyperspace.emit()
		sounded.emit("jump_in")
		logged.emit("ship.hyperspace_in", {"position": [body.position.x, body.position.y]})
	var pressed := orders.hyperspace and not _jump_held
	_jump_held = orders.hyperspace
	if jump.is_busy():
		return
	if pressed and energy >= JUMP_COST:
		energy -= JUMP_COST
		_beam_left = 0.0
		jump.start()
		sounded.emit("jump_out")
		logged.emit("ship.hyperspace_out", {})
		return
	facing = wrapf(facing + orders.turn * TURN_RATE * own, -PI, PI)
	if orders.thrust and energy > THRUST_COST * own:
		_thrusting = true
		energy -= THRUST_COST * own
		body.velocity += nose() * THRUST * own
	if orders.missile and is_missile_ready():
		energy -= SHOT_COST
		_missile_at = body.clock + MISSILE_RELOAD
		fired_missile.emit()
		sounded.emit("missile")
		logged.emit("ship.shot", {"weapon": "missile"})
	if orders.beam and is_beam_ready():
		energy -= SHOT_COST
		_beam_at = body.clock + BEAM_RELOAD
		_beam_left = BEAM_TIME
		_beam_landed = false
		sounded.emit("beam")
		logged.emit("ship.shot", {"weapon": "beam"})


func is_missile_ready() -> bool:
	return body.clock >= _missile_at and energy >= SHOT_COST


func is_beam_ready() -> bool:
	return body.clock >= _beam_at and energy >= SHOT_COST


func _transfer(way: int, own: float) -> void:
	var amount := TRANSFER * own
	if way > 0:
		amount = minf(amount, minf(energy, FULL_POOL - shield))
	else:
		amount = minf(amount, minf(shield, FULL_POOL - energy))
	transferring = way if amount > 0.0 else 0
	shield += amount * transferring
	energy -= amount * transferring


## Sounds the low-shield alarm: three times on going low, again after each hit, and
## faster without a break at zero.
func _warn() -> void:
	var low := shield < LOW_SHIELD
	if low and not _was_low:
		_alarms_left = 3
	_was_low = low
	if not low or body.clock < _alarm_at:
		return
	if shield <= 0.0:
		_alarm_at = body.clock + URGENT_GAP
		sounded.emit("alarm_%s_urgent" % letter)
		logged.emit("ship.shield_alarm", {"shield": shield})
	elif _alarms_left > 0:
		_alarms_left -= 1
		_alarm_at = body.clock + ALARM_GAP
		sounded.emit("alarm_" + letter)
		logged.emit("ship.shield_alarm", {"shield": shield})


## A hit with no shield left destroys the ship.
func damage(amount: float, weapon: String, by: String) -> void:
	sounded.emit("hit")
	if shield <= 0.0:
		is_dead = true
		sounded.emit("explode_" + letter)
	else:
		shield = maxf(0.0, shield - amount)
		_bubble_left = BUBBLE_TIME
		_alarms_left = maxi(_alarms_left, 1)
	logged.emit("ship.hit", {"by": by, "weapon": weapon, "shield": shield})
	if is_dead:
		lost_to = weapon
		logged.emit("ship.lost", {"by": by, "cause": lost_to})


func fall() -> void:
	is_dead = true
	is_falling = true
	sounded.emit("horizon")
	lost_to = "horizon"
	logged.emit("ship.lost", {"cause": lost_to})


func _beam_starts_inside_horizon(start: Vector2) -> bool:
	return start.length_squared() < Field.HORIZON * Field.HORIZON


## How far a beam outside the horizon reaches: to the target's shield, the hole, or off the screen.
func _beam_reach(start: Vector2, target: Ship) -> float:
	var far := start + nose() * BEAM_RANGE
	var part := 1.0
	var hole := Geometry2D.segment_intersects_circle(start, far, Vector2.ZERO, Field.HORIZON)
	if hole >= 0.0:
		part = hole
	if target.is_here():
		var hit := _beam_hit(start, far, target)
		if hit >= 0.0:
			part = minf(part, hit)
	return part * BEAM_RANGE


func _beam_hit(start: Vector2, far: Vector2, target: Ship) -> float:
	if start.distance_to(target.body.position) < Duel.SHIELD_RADIUS:
		return 0.0
	if start == far:
		return -1.0
	return Geometry2D.segment_intersects_circle(start, far, target.body.position, Duel.SHIELD_RADIUS)


## Find both ships' hits before dealing damage, so a hit cannot cancel the other ship's hit.
func beam_hits(target: Ship) -> bool:
	if is_dead or _beam_left <= 0.0 or _beam_landed or not target.is_here():
		return false
	var start := body.position + nose() * NOSE
	if _beam_starts_inside_horizon(start):
		return false
	var reach := _beam_reach(start, target)
	return _beam_hit(start, start + nose() * reach * 1.001, target) >= 0.0


## A beam does its damage once, the first time it touches.
func land_beam(target: Ship) -> void:
	_beam_landed = true
	target.damage(BEAM_DAMAGE, "beam", letter)


func show_now(target: Ship, delta: float) -> void:
	_beam.visible = _beam_left > 0.0 and not is_dead
	_bubble.visible = _bubble_left > 0.0 and is_here()
	if is_falling:
		_show_fall(delta)
		return
	_hull.visible = not is_dead
	jump.visible = not is_dead
	if is_dead:
		return
	var at := Field.to_scene(body.position)
	var ahead := Field.to_scene(nose())
	_hull.position = at
	_hull.basis = Basis.looking_at(ahead).scaled(Vector3.ONE * SCALE)
	jump.redshift(field.reddening(body.position), 0.0)
	jump.show_at(_hull, at, ahead)
	_flames.visible = _thrusting or jump.engines_lit()
	_strobe.visible = fmod(body.clock, 1.0) < 0.16 and not jump.is_cut()
	_bubble.position = at
	(_bubble.material_override as ShaderMaterial).set_shader_parameter("strength", 1.6 * _bubble_left / BUBBLE_TIME)
	if _beam.visible:  # Fixed to the nose, so it swings and drifts with the ship.
		var start := body.position + nose() * NOSE
		var reach := 0.0 if _beam_starts_inside_horizon(start) else _beam_reach(start, target)
		if reach <= 0.0:
			_beam.visible = false
			return
		_beam.position = at + ahead * (NOSE + reach / 2.0)
		_beam.basis = Basis.looking_at(ahead) * Basis.from_scale(Vector3(1.0, 1.0, maxf(reach, 0.01)))


## A captured ship seen from far away: it hangs at the horizon, stretches, reddens and goes dark.
func _show_fall(delta: float) -> void:
	_fallen += delta
	var part := _fallen / Field.FALL_TIME
	_hull.visible = part < 1.0
	_hull.position = Field.to_scene(body.position)
	_hull.basis = Field.tide(body.position, part) \
		* Basis.looking_at(Field.to_scene(nose())).scaled(Vector3.ONE * SCALE)
	_strobe.visible = false
	_flames.visible = false
	var look := Field.fall_colour(part)
	jump.redshift(look.x, look.y)
