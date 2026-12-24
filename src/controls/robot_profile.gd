class_name RobotProfile
extends RefCounted
## A robot's skill preset and its adjustable dials. Each pilot owns its copy.

enum Level { EASY, NORMAL, HARD, EXTREME }
enum Weapon { BOTH, MISSILE, BEAM, NONE }

const NAMES: Array[String] = ["Easy", "Normal", "Hard", "Extreme"]
const WEAPONS: Array[String] = ["both", "missile", "beam", "none"]
const MAX_PAUSE := 1200  ## Ten seconds at the game's 120 Hz physics rate.

var level: Level
var aim_error := 0.07
var danger_ticks := 6

var weapon := Weapon.BOTH
var fire_pause := Vector2i(70, 190):
	set(value):
		var first := clampi(value.x, 0, MAX_PAUSE)
		fire_pause = Vector2i(first, clampi(value.y, first, MAX_PAUSE))
var distance := 9.0:
	set(value): distance = clampf(value, 0.0, Field.SIZE.length())
var hole_margin := 5.0:
	set(value): hole_margin = clampf(value, Field.HORIZON, Field.SIZE.y / 2.0)
var energy_reserve := 10.0:
	set(value): energy_reserve = clampf(value, 0.0, ShipState.FULL_POOL)
var shield_goal := 24.0:
	set(value): shield_goal = clampf(value, 0.0, ShipState.FULL_POOL)
var jump_below := 14.0:
	set(value): jump_below = clampf(value, 0.0, ShipState.FULL_POOL)
var dodge := false


func _init(preset: Level = Level.NORMAL) -> void:
	level = preset
	match level:
		Level.EASY:
			aim_error = 0.16
			danger_ticks = 48
			fire_pause = Vector2i(120, 280)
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
