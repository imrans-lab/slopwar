class_name SlowHarvest
extends Node3D
## Turns the two drill shafts on the imported miner.

@onready var _upper: Node3D = $SlowHarvestModel/slow_harvest/auger_upper
@onready var _lower: Node3D = $SlowHarvestModel/slow_harvest/auger_lower
@onready var _drive: Node3D = $SlowHarvestModel/slow_harvest/drive_glow


func turn_drills(delta: float, speed := .75) -> void:
	_upper.rotate_object_local(Vector3.BACK, speed * delta)
	_lower.rotate_object_local(Vector3.BACK, -speed * delta)


func show_drive(lit: bool) -> void:
	_drive.visible = lit
