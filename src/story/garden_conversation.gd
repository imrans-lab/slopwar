class_name GardenConversation
extends RefCounted
## The gardener listens for three different answers in the fixed order of tones.

const RIGHT: Array[int] = [2, 0, 1]

var right := 0


static func is_right(exchange: int, choice: int) -> bool:
	return choice == RIGHT[exchange]


func hear(exchange: int, choice: int) -> void:
	if is_right(exchange, choice):
		right += 1


func won_over() -> bool:
	return right >= 2
