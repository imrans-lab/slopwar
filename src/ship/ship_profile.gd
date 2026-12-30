class_name ShipProfile
extends RefCounted
## Hull choice and combat numbers. Each ship owns one profile, independently of its seat.

enum Kind { LANCE, BASTION, MANTA }

const NAMES: Array[String] = ["Lance", "Bastion", "Manta"]

var kind: Kind
var recharge := 0.5
var shield_loss := 1.0
var torpedo_damage := 2.0
var torpedo_cost := 0.5
var torpedo_speed := 4.0
var torpedo_life := 14.0
var torpedo_rack := 8  ## Zero means the ship fires directly from its energy pool.
var torpedo_reload := 2.0
var torpedo_turn := 0.0  ## Radians per second of torpedo time.
var beam_damage := 2.0
var beam_cost := 1.0
var beam_reload := 1.0
var beam_range := 45.0
var continuous_beam := false
var robot_beam_hold := 0.0  ## Ship seconds per attack.
var robot_torpedo_burst_scale := 1


func _init(hull: Kind) -> void:
	kind = hull
	if kind == Kind.MANTA:
		recharge = 1.0
		shield_loss = 2.0
		torpedo_damage = 1.25
		torpedo_cost = 0.25
		torpedo_speed = 7.0
		torpedo_life = 2.0
		torpedo_rack = 0
		torpedo_reload = 0.0
		torpedo_turn = deg_to_rad(10.0)
		beam_damage = 0.65
		beam_cost = 0.2
		beam_reload = 0.2
		beam_range = 10.0
		continuous_beam = true
		robot_beam_hold = 1.0
		robot_torpedo_burst_scale = 2
