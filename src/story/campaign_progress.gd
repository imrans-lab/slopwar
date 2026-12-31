class_name CampaignProgress
extends RefCounted
## What the fleet carries from one mission to the next.

const ESCORTS := 4

var lances_left: int
var kid_rescued: bool


func _init(lances: int, kid: bool) -> void:
	lances_left = lances
	kid_rescued = kid


func finish_first_fight(winner: int, timed_out: bool) -> bool:
	kid_rescued = winner != 1 and not timed_out
	return finish_fight(winner, timed_out)


func finish_fight(winner: int, timed_out: bool) -> bool:
	var lance_lost := winner != 0 and not timed_out
	if lance_lost:
		lances_left = maxi(0, lances_left - 1)
	return lance_lost
