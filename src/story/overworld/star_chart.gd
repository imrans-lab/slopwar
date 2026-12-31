class_name StarChart
extends RefCounted
## The authored neighbourhood. The rest of the galaxy is scenery.

enum Kind { SPACE, GARDEN, HOLE, BELT, STAR, PAIR }

const START := 0
const GARDEN := 1
const DRAIN := 2
const GRAVEL := 3
const DIM := 4
const BIG_BLUE := 5
const PAIR := 6
const LAMP := 7

const LINKS: Array[Vector2i] = [
	Vector2i(START, GARDEN), Vector2i(START, DIM), Vector2i(START, GRAVEL),
	Vector2i(GARDEN, BIG_BLUE), Vector2i(GRAVEL, DRAIN), Vector2i(GRAVEL, PAIR),
	Vector2i(DIM, PAIR), Vector2i(BIG_BLUE, LAMP), Vector2i(DRAIN, LAMP),
]

const NAV := MissionLines.Speaker.NAV
const OPS := MissionLines.Speaker.OPS
const KID := MissionLines.Speaker.KID

var stars: Array[Star] = [
	Star.new("Arrival", Vector2(728, 447), Kind.SPACE, Color("#a3d7ec"),
		"Nothing there. That's where we came in.", [], MissionLines.Line.new(NAV, "Here again. It hasn't improved."), 0),
	Star.new("The Garden", Vector2(1242, 326), Kind.GARDEN, Color("#adf0b6"),
		"Water. A lot of it, for such a little rock.", [], MissionLines.Line.new(OPS, "Don't touch anything."), 1),
	Star.new("The Drain", Vector2(1310, 798), Kind.HOLE, Color("#f7b478"),
		"That one isn't a star any more.", [
			MissionLines.Line.new(NAV, "Don't lean on anything."),
			MissionLines.Line.new(OPS, "It's pretty."),
			MissionLines.Line.new(NAV, "So is a cliff."),
		], MissionLines.Line.new(NAV, "Still draining.")),
	Star.new("Gravel", Vector2(963, 723), Kind.BELT, Color("#dac4ac"),
		"Rocks. Thousands. Nobody has tidied.", [
			MissionLines.Line.new(OPS, "Ore as far as I can see."),
			MissionLines.Line.new(NAV, "We're full."),
			MissionLines.Line.new(OPS, "I can still look."),
		], MissionLines.Line.new(OPS, "Hello, rocks.")),
	Star.new("Dim", Vector2(339, 263), Kind.STAR, Color("#f2968e"),
		"Small, red, half asleep.", [
			MissionLines.Line.new(NAV, "Nothing here. It's very good at it."),
		], MissionLines.Line.new(NAV, "Shh.")),
	Star.new("Big Blue", Vector2(1585, 163), Kind.STAR, Color("#a4cdff"),
		"Very bright. Very pleased with itself.", [
			MissionLines.Line.new(OPS, "I can see my bones."),
			MissionLines.Line.new(NAV, "Curtains, please."),
		], MissionLines.Line.new(NAV, "Curtains.")),
	Star.new("The Pair", Vector2(299, 686), Kind.PAIR, Color("#fac790"),
		"Two stars. They're going round each other.", [
			MissionLines.Line.new(NAV, "Forty million years, and neither will go first."),
		], MissionLines.Line.new(NAV, "Still going round.")),
	Star.new("Lamp", Vector2(1645, 526), Kind.STAR, Color("#ffe298"),
		"Yellow. Steady. A bit like home.", [
			MissionLines.Line.new(OPS, "Is it home?"),
			MissionLines.Line.new(NAV, "No."),
			MissionLines.Line.new(OPS, "It's nice, though."),
			MissionLines.Line.new(KID, "Are we there yet?"),
		], MissionLines.Line.new(NAV, "Still not home.")),
]

var opening: Array[MissionLines.Line] = [
	MissionLines.Line.new(NAV, "Home is that way. Several galaxies."),
	MissionLines.Line.new(OPS, "And nearer?"),
	MissionLines.Line.new(NAV, "Nearer, there's everything else."),
]


class Star:
	extends RefCounted

	var title: String
	var at: Vector2
	var kind: Kind
	var tint: Color
	var mission: int
	var scan: String
	var arrival: Array[MissionLines.Line]
	var revisited: MissionLines.Line

	func _init(label: String, position: Vector2, type: Kind, colour: Color, scan_text: String,
			first: Array[MissionLines.Line], again: MissionLines.Line, encounter := -1) -> void:
		title = label
		at = position
		kind = type
		tint = colour
		mission = encounter
		scan = scan_text
		arrival = first
		revisited = again

	func kind_name() -> String:
		match kind:
			Kind.SPACE: return "Deep space"
			Kind.GARDEN: return "Garden"
			Kind.HOLE: return "Black hole"
			Kind.BELT: return "Asteroid field"
			Kind.PAIR: return "Double star"
		return "Star"


static func neighbours(star: int) -> Array[int]:
	var nearby: Array[int] = []
	for link in LINKS:
		if link.x == star:
			nearby.append(link.y)
		elif link.y == star:
			nearby.append(link.x)
	return nearby


## A repeat press cycles the links in that direction, best aligned first. The sectors overlap, so a diagonal link answers to both.
func links_in_direction(star: int, heading: Vector2i) -> Array[int]:
	var direction := Vector2(heading).normalized()
	var origin := stars[star].at
	var choices: Array[int] = []
	for other in neighbours(star):
		var ray := stars[other].at - origin
		if direction.dot(ray.normalized()) > .35:
			choices.append(other)
	choices.sort_custom(func(a: int, b: int) -> bool:
		var first := stars[a].at - origin
		var second := stars[b].at - origin
		var first_alignment := direction.dot(first.normalized())
		var second_alignment := direction.dot(second.normalized())
		if is_equal_approx(first_alignment, second_alignment):
			return first.length_squared() < second.length_squared()
		return first_alignment > second_alignment)
	return choices
