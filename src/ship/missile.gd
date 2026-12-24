class_name Missile
extends Node3D
## An unguided missile. Gravity bends its path and slows its time.

const MODEL := preload("res://assets/generated/missile.glb")
const THICKNESS := Vector3(0.2, 0.2, 0.12)  ## Thicker than life, so it reads from above.
const SPEED := 5.0  ## Faster than the ship that fired it.
const LIFE := 9.0  ## In the missile's own seconds, like the next one.
const ARMING_TIME := 0.5  ## Until then it cannot hit the ship that fired it.
const DAMAGE := 4.0

var body: GravityWell.Body
var fired_by: Ship
var _field: Field
var _model: Node3D = MODEL.instantiate()
var _skins: Array[ShaderMaterial] = []
var _falling := -1.0  ## Seconds since the horizon caught it, or -1.


func _init(field: Field, firing: Ship) -> void:
	_field = field
	fired_by = firing
	body = launched_from(firing, firing.nose())
	_skins = HullSkin.dress(_model)
	add_child(_model)


## Where a missile fired along `nose` starts, and how fast.
static func launched_from(firing: Ship, nose: Vector2) -> GravityWell.Body:
	var start := firing.body
	return GravityWell.Body.new(start.position + nose * Ship.NOSE,
		nose * (SPEED + maxf(0.0, start.velocity.dot(nose))))


func can_hit(ship: Ship) -> bool:
	return _falling < 0.0 and (ship != fired_by or body.clock > ARMING_TIME)


## Returns true at the moment the horizon catches it.
func advance(delta: float) -> bool:
	if _falling >= 0.0:
		_falling += delta
	elif _field.is_captured(body.position):
		_falling = 0.0
		return true
	return false


func is_spent() -> bool:
	return body.clock > LIFE or _falling > Field.FALL_TIME


func show_now() -> void:
	var part := maxf(0.0, _falling / Field.FALL_TIME)
	var look := Vector2(_field.reddening(body.position), 0.0) if _falling < 0.0 else Field.fall_colour(part)
	_model.position = Field.to_scene(body.position)
	_model.basis = Field.tide(body.position, part) * Basis.looking_at(Field.to_scene(body.velocity)) \
		* Basis.from_scale(THICKNESS)
	HullSkin.redshift(_skins, look.x, look.y)
