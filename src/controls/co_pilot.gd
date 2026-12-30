class_name CoPilot
extends RefCounted
## A player's session permission and the agent's standing orders for one ship.

const FIRE_MODES: Array[String] = ["hold", "when_likely_hit"]
const DEFAULT_GOAL := 24.0
const DEFAULT_RESERVE := 10.0
const REFILL_GAP := 4.0
const REFILL_RESERVE_MARGIN := 0.5  ## Leave room for the last transfer tick.

var allowed := false
var active := false
var _shield_goal := DEFAULT_GOAL
var _energy_reserve := DEFAULT_RESERVE
var _torpedo := "hold"
var _beam := "hold"
var _transfer := 0


func begin_round() -> void:
	_transfer = 0


func clear_orders() -> void:
	active = false
	_shield_goal = DEFAULT_GOAL
	_energy_reserve = DEFAULT_RESERVE
	_torpedo = "hold"
	_beam = "hold"
	_transfer = 0


func status() -> Dictionary:
	return {"allowed": allowed, "active": active, "shield_goal": _shield_goal, "energy_reserve": _energy_reserve,
		"torpedo": _torpedo, "beam": _beam}


## Validate the whole update before applying any of it.
func configure(changes: Dictionary) -> String:
	if changes.is_empty():
		return "Provide a shield goal, energy reserve or weapon order"
	for key: String in changes:
		var value: Variant = changes[key]
		match key:
			"shield_goal", "energy_reserve":
				if not (value is int or value is float) or not (value >= 0.0 and value <= ShipState.FULL_POOL):
					return "%s must be between 0 and %d" % [key, int(ShipState.FULL_POOL)]
			"torpedo", "beam":
				if not value is String or value not in FIRE_MODES:
					return "%s must be hold or when_likely_hit" % key
			_:
				return "Use shield_goal, energy_reserve, torpedo or beam"
	_shield_goal = changes.get("shield_goal", _shield_goal)
	_energy_reserve = changes.get("energy_reserve", _energy_reserve)
	_torpedo = changes.get("torpedo", _torpedo)
	_beam = changes.get("beam", _beam)
	active = true
	return ""


func balance(orders: Orders, ship: ShipState) -> void:
	if orders.manual_transfer:
		_transfer = 0
	else:
		var reserve := _minimum_energy() + REFILL_RESERVE_MARGIN
		_transfer = FlightAssist.transfer(ship, _shield_goal, reserve, _shield_goal - REFILL_GAP, _transfer)
		orders.transfer = _transfer


func wants_torpedo(ship: ShipState, target: ShipState) -> bool:
	return _torpedo != "hold" and ship.is_torpedo_ready() and _can_spend(ship, ship.profile.torpedo_cost) \
		and FlightAssist.torpedo_would_hit(ship, target, ship.nose())


func wants_beam(ship: ShipState, target: ShipState) -> bool:
	return _beam != "hold" and ship.is_beam_ready() and _can_spend(ship, ship.profile.beam_cost) \
		and FlightAssist.beam_path_clear(ship, target) and ship.beam_would_hit(target)


func _can_spend(ship: ShipState, cost: float) -> bool:
	return ship.energy - cost >= _minimum_energy()


func _minimum_energy() -> float:
	return maxf(_energy_reserve, ShipState.JUMP_COST)
