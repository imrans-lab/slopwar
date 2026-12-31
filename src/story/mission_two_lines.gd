class_name MissionTwoLines
extends RefCounted
## What the gardener, Number Nine and the fleet say around the prize garden.

const Line := MissionLines.Line
const Speaker := MissionLines.Speaker
const Face := MissionLines.Face


static func opening(kid: bool) -> Array[MissionLines.Line]:
	var lines: Array[MissionLines.Line] = [
		Line.new(Speaker.NAV, "Water! On that little rock. You can see it from here."),
		Line.new(Speaker.OPS, "Out here? Just sitting there?"),
		Line.new(Speaker.NAV, "Nobody about. Drill beside it. There must be more underneath.",
			Face.CALM, &"" if kid else &"drill"),
	]
	if kid:
		lines.append(Line.new(Speaker.KID, "Can I press something?"))
		lines.append(Line.new(Speaker.OPS, "No.", Face.CALM, &"drill"))
	lines.append_array([
		Line.new(Speaker.OPS, "The drill’s gone soft.", Face.ALARMED, &"squelch"),
		Line.new(Speaker.NAV, "Rocks don’t go soft."),
		Line.new(Speaker.OPS, "This one has little trees on it. In spirals."),
		Line.new(Speaker.NAV, "Contact! Coming in fast. It’s green.", Face.ALARMED, &"contact"),
		Line.new(Speaker.OPS, "Lance One, go and say hello. And possibly sorry."),
	])
	return lines


static func first_contact(kid: bool) -> Array[MissionLines.Line]:
	var lines: Array[MissionLines.Line] = [
		Line.new(Speaker.GARDENER, "Ninety years! Ninety years, and you put a HOLE in it!", Face.FIERCE, &"comm_open"),
	]
	if kid:
		lines.append(Line.new(Speaker.KID, "Never say sorry. That’s how they get you."))
	lines.append(Line.new(Speaker.GARDENER, "Number Nine sent you, didn’t he?", Face.ALARMED))
	return lines


static func choices(exchange: int) -> Array[String]:
	match exchange:
		0: return ["Just passing! Lovely rock.", "Nobody sends us anywhere.", "We thought it was only a rock. We’re sorry."]
		1: return ["Those spirals must have taken patience.", "I see a hole. It’s a good hole.", "I don’t know much about plants."]
	return ["Tell them it’s a second pond.", "Tell them Number Nine did it.", "Tell them it was our fault."]


static func reply(exchange: int, choice: int) -> Array[MissionLines.Line]:
	var responses: Array[String]
	match exchange:
		0: responses = ["ROCK?", "That is exactly what Number Nine would tell you to say.", "Only a… you really don’t know what this is."]
		1: responses = ["You noticed the spirals? Nobody notices the spirals.", "A GOOD hole?", "Clearly."]
		_: responses = ["It is a HOLE.", "Oh. Oh, I like you.", "And lose with an excuse? To HIM?"]
	var look := Face.CALM if GardenConversation.is_right(exchange, choice) else Face.FIERCE
	var lines: Array[MissionLines.Line] = [
		Line.new(Speaker.PILOT, choices(exchange)[choice]),
		Line.new(Speaker.GARDENER, responses[choice], look),
	]
	if exchange == 0:
		lines.append(Line.new(Speaker.GARDENER, "Look at it! Tell me what you see.", Face.ALARMED))
	elif exchange == 1:
		lines.append(Line.new(Speaker.GARDENER, "Number Nine has won eleven years running. ELEVEN. He puts salt in people’s ponds.", Face.FIERCE))
		lines.append(Line.new(Speaker.GARDENER, "The judging is on Thursday. What do I tell the judges?", Face.ALARMED))
	return lines


static func before_fight(won_over: bool) -> Array[MissionLines.Line]:
	if not won_over:
		return [Line.new(Speaker.GARDENER, "Then YOU can go in the compost!", Face.FIERCE)]
	return [
		Line.new(Speaker.GARDENER, "Fill it in. Nicely. And you may keep what you dug."),
		Line.new(Speaker.NAV, "Second contact! Also green. No. Purple.", Face.ALARMED, &"contact"),
		Line.new(Speaker.RIVAL, "Oh dear, a hole. What a pity. Let me make it bigger."),
		Line.new(Speaker.OPS, "Lance One, we did make the hole. We’d better guard it."),
	]


static func ending(rival: bool, winner: int, timed_out: bool, lances: int) -> Array[MissionLines.Line]:
	if timed_out:
		return [Line.new(Speaker.GARDENER, "The judges are here! Everybody look normal!", Face.ALARMED)]
	if winner < 0:
		return [Line.new(Speaker.OPS, "Two pods. One of them is shouting about Thursday.", Face.CALM, &"eject"),
			_losses(lances)]
	if winner == 0 and rival:
		return [
			Line.new(Speaker.RIVAL, "My petals!", Face.CRESTFALLEN, &"eject"),
			Line.new(Speaker.GARDENER, "You fight like a weed. I mean that kindly."),
			Line.new(Speaker.GARDENER, "The judges came. Second prize!"),
			Line.new(Speaker.OPS, "Who won?"),
			Line.new(Speaker.GARDENER, "Number Four. Nobody was watching Number Four."),
		]
	if winner == 0:
		return [
			Line.new(Speaker.GARDENER, "My ship! My rock! My Thursday!", Face.FIERCE, &"eject"),
			Line.new(Speaker.NAV, "We filled in the hole."),
			Line.new(Speaker.GARDENER, "With WHAT?", Face.ALARMED),
			Line.new(Speaker.OPS, "Time to go."),
		]
	if rival:
		return [
			Line.new(Speaker.OPS, "We have your pod, Lance One.", Face.CALM, &"eject"),
			Line.new(Speaker.RIVAL, "There. Much bigger."),
			Line.new(Speaker.GARDENER, "The judges call it “daring”. Third prize. I have never had third prize.", Face.ALARMED),
			Line.new(Speaker.OPS, "Is that good?"),
			Line.new(Speaker.GARDENER, "I have never had ANY prize."),
			_losses(lances),
		]
	return [
		Line.new(Speaker.OPS, "We have your pod, Lance One.", Face.CALM, &"eject"),
		Line.new(Speaker.GARDENER, "And take your drill with you!", Face.FIERCE),
		Line.new(Speaker.NAV, "We got the water, at least."),
		_losses(lances),
	]


static func _losses(lances: int) -> MissionLines.Line:
	if lances == 0:
		return Line.new(Speaker.OPS, "No Lances left. The engineers can patch one together.")
	var remaining := "One Lance left." if lances == 1 else "%d Lances left." % lances
	return Line.new(Speaker.OPS, remaining)
