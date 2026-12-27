class_name RobotProfile
extends RefCounted
## A robot's skill preset and its adjustable dials. Each pilot owns its copy.

enum Level { EASY, NORMAL, HARD, EXTREME }
enum Weapon { BOTH, TORPEDO, BEAM, NONE }

const NAMES: Array[String] = ["Easy", "Normal", "Hard", "Extreme"]
const WEAPONS: Array[String] = ["both", "torpedo", "beam", "none"]
const TORPEDO_BURSTS: Array[int] = [2, 3, 5, 8]
const MIN_PAUSE := 0
const MAX_PAUSE := 1200  ## Ten seconds at the game's 120 Hz physics rate.

var level: Level
var torpedo_burst: int:
	get: return TORPEDO_BURSTS[level]
var aim_error := 0.07
var danger_ticks := 6

var weapon := Weapon.BOTH
var fire_pause := Vector2i(70, 190):
	set(value):
		var first := clampi(value.x, MIN_PAUSE, MAX_PAUSE)
		fire_pause = Vector2i(first, clampi(value.y, first, MAX_PAUSE))
var distance := 9.0:
	set(value): distance = _bounded(&"distance", value)
var hole_margin := 5.0:
	set(value): hole_margin = _bounded(&"hole_margin", value)
var energy_reserve := 10.0:
	set(value): energy_reserve = _bounded(&"energy_reserve", value)
var shield_goal := 24.0:
	set(value): shield_goal = _bounded(&"shield_goal", value)
var jump_below := 14.0:
	set(value): jump_below = _bounded(&"jump_below", value)
var dodge := false


func _init(preset: Level = Level.NORMAL) -> void:
	level = preset
	match level:
		Level.EASY:
			aim_error = 0.25
			danger_ticks = 48
			fire_pause = Vector2i(240, 520)
			jump_below = 0.0
		Level.HARD:
			aim_error = 0.03
			fire_pause = Vector2i(36, 96)
			jump_below = 20.0
		Level.EXTREME:
			aim_error = 0.0
			fire_pause = Vector2i(20, 60)
			shield_goal = 40.0
			dodge = true


func copy() -> RobotProfile:
	var result := RobotProfile.new(level)
	result.weapon = weapon
	result.fire_pause = fire_pause
	result.distance = distance
	result.hole_margin = hole_margin
	result.energy_reserve = energy_reserve
	result.shield_goal = shield_goal
	result.jump_below = jump_below
	result.dodge = dodge
	return result


func dials() -> Dictionary:
	var pause: Array[int] = [fire_pause.x, fire_pause.y]
	return {"weapon": WEAPONS[weapon], "fire_pause": pause,
		"distance": distance, "hole_margin": hole_margin, "energy_reserve": energy_reserve,
		"shield_goal": shield_goal, "jump_below": jump_below, "dodge": dodge}


func label() -> String:
	return NAMES[level] + (", adjusted" if dials() != RobotProfile.new(level).dials() else "")


## Apply to a fresh candidate so a refused dial cannot change a live pilot.
func apply_dials(changes: Dictionary) -> String:
	for dial: String in changes:
		var value: Variant = changes[dial]
		match dial:
			"weapon":
				var choice := WEAPONS.find(value)
				if choice < 0: return "weapon must be both, torpedo, beam or none"
				weapon = choice as Weapon
			"dodge":
				if not value is bool: return "dodge must be true or false"
				dodge = value
			"fire_pause":
				if not _valid_pause(value): return "fire_pause needs two ordered integer ticks from %d to %d" % [MIN_PAUSE, MAX_PAUSE]
				var ticks: Array = value
				var first: float = ticks[0]
				var last: float = ticks[1]
				fire_pause = Vector2i(int(first), int(last))
			_:
				var bounds := dial_bounds(dial)
				if bounds.is_empty(): return "Unknown dial. Use " + ", ".join(PackedStringArray(dials().keys()))
				if not (value is int or value is float) or not (value >= bounds[0] and value <= bounds[1]):
					return "%s must be between %.1f and %.1f" % [dial, bounds[0], bounds[1]]
				set(dial, value)
	return ""


static func _valid_pause(value: Variant) -> bool:
	if not value is Array: return false
	var ticks: Array = value
	if ticks.size() != 2: return false
	for tick: Variant in ticks:
		if not (tick is int or tick is float) or not (tick >= MIN_PAUSE and tick <= MAX_PAUSE): return false
		var count: float = tick
		if floorf(count) != count: return false
	return ticks[0] <= ticks[1]


static func dial_bounds(dial: String) -> Array[float]:
	match dial:
		"distance": return [0.0, floorf(Field.SIZE.length() * 10.0) / 10.0]
		"hole_margin": return [Field.HORIZON, Field.HEIGHT / 2.0]
		"energy_reserve", "shield_goal", "jump_below": return [0.0, ShipState.FULL_POOL]
	return []


static func _bounded(dial: String, value: float) -> float:
	var bounds := dial_bounds(dial)
	return clampf(value, bounds[0], bounds[1])
