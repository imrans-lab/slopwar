class_name CampaignProgress
extends RefCounted
## What the fleet carries from one mission to the next.

const ESCORTS := 4

var chart := StarChart.new()
var lances_left: int
var kid_rescued: bool
var star: int
var visited: Array[int] = []
var scanned: Array[int] = []
var completed: Array[int] = []
var months_aboard := 0.0
var has_opened_map := false
var has_seen_turn := false


func _init(lances: int, kid: bool, origin := StarChart.START) -> void:
	lances_left = lances
	kid_rescued = kid
	star = origin
	visited.append(origin)
	if origin == StarChart.GARDEN:
		# The Mission 2 playtest shortcut starts with the first rescue already behind the fleet.
		visited.push_front(StarChart.START)
		completed.append(StarChart.START)


func pending_mission() -> int:
	return -1 if star in completed else chart.stars[star].mission


func finish_mission() -> void:
	assert(pending_mission() >= 0)
	completed.append(star)


func scan_neighbours() -> Array[int]:
	var nearby := StarChart.neighbours(star)
	for other in nearby:
		if other not in scanned:
			scanned.append(other)
	return nearby


func arrive(destination: int, months: float) -> void:
	assert(destination in StarChart.neighbours(star))
	star = destination
	months_aboard += months
	if destination not in visited:
		visited.append(destination)


func finish_first_fight(winner: int, timed_out: bool) -> bool:
	kid_rescued = winner != 1 and not timed_out
	return finish_fight(winner, timed_out)


func finish_fight(winner: int, timed_out: bool) -> bool:
	var lance_lost := winner != 0 and not timed_out
	if lance_lost:
		lances_left = maxi(0, lances_left - 1)
	return lance_lost
