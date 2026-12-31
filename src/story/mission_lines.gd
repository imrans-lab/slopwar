class_name MissionLines
extends RefCounted

enum Speaker { OPS, NAV, FUGITIVE, PILOT, KID, GARDENER, RIVAL }
enum Face { CALM, ALARMED, FIERCE, CRESTFALLEN }
enum Ending { RESCUE, ESCAPED, TIME, BOTH }

const NAMES: Array[String] = ["Ops", "Nav", "Fugitive", "Lance One", "The kid", "Gardener", "Number Nine"]
const TONES: Array[String] = ["Friendly", "Hostile", "Humble"]


class Line:
	var speaker: Speaker
	var text: String
	var face: Face
	var cue: StringName

	func _init(who: Speaker, words: String, look: Face = Face.CALM, sound: StringName = &"") -> void:
		speaker = who
		text = words
		face = look
		cue = sound


static func opening() -> Array[Line]:
	return [
		Line.new(Speaker.OPS, "Jump complete. All four Lances with us. Nobody’s inside a rock."),
		Line.new(Speaker.NAV, "Lovely. How far off are we this time?"),
		Line.new(Speaker.NAV, "That can’t be right.", Face.ALARMED),
		Line.new(Speaker.OPS, "How far?", Face.ALARMED),
		Line.new(Speaker.NAV, "I’ll do it again."),
		Line.new(Speaker.NAV, "Same answer. That smudge behind us is home. The whole galaxy, I mean.", Face.ALARMED),
		Line.new(Speaker.OPS, "We packed for three days."),
		Line.new(Speaker.NAV, "Contact! One ship, small, close by.", Face.ALARMED, &"contact"),
		Line.new(Speaker.OPS, "Good. Lance One, go and ask for directions. Politely."),
	]


static func first_contact() -> Array[Line]:
	return [
		Line.new(Speaker.FUGITIVE, "You’ll never take me alive, copper!", Face.ALARMED, &"comm_open"),
		Line.new(Speaker.OPS, "He says we’re copper."),
		Line.new(Speaker.NAV, "Tell him we’re mostly iron."),
	]


static func choices(exchange: int) -> Array[String]:
	if exchange == 0:
		return ["Hello! We’re a bit lost.", "Point that somewhere else.", "Sorry to bother you. We need help."]
	return ["Nobody here is a copper.", "Last warning.", "Please don’t shoot."]


static func reply(exchange: int, tone: int) -> Array[Line]:
	var answers: Array[String] = ["That’s what they always say! Friendly cop!", "I knew it! Bad cop!",
		"A trick! Police are never sorry!"]
	if exchange == 1:
		answers = ["Undercover! Even worse!", "Ha! There’s always one more warning!", "Then stop chasing me!"]
	var lines: Array[Line] = [Line.new(Speaker.PILOT, choices(exchange)[tone]),
		Line.new(Speaker.FUGITIVE, answers[tone], Face.ALARMED if tone != 1 else Face.FIERCE)]
	if exchange == 1 and tone == 2:
		lines.append(Line.new(Speaker.PILOT, "We came out of nowhere."))
		lines.append(Line.new(Speaker.FUGITIVE, "Exactly!", Face.FIERCE))
	return lines


static func warning() -> Array[Line]:
	return [
		Line.new(Speaker.FUGITIVE, "Stay back! I know how to use this!", Face.FIERCE),
		Line.new(Speaker.FUGITIVE, "I know how to use most of this!", Face.ALARMED),
	]


static func ending(result: Ending) -> Array[Line]:
	match result:
		Ending.ESCAPED:
			return [
				Line.new(Speaker.OPS, "We have your pod, Lance One. He’s running.", Face.CALM, &"eject"),
				Line.new(Speaker.NAV, "He left his indicator on."),
				Line.new(Speaker.OPS, "Three Lances left. We can’t build another. Let’s be more polite next time."),
			]
		Ending.TIME:
			return [
				Line.new(Speaker.FUGITIVE, "My mother is going to notice the time!", Face.ALARMED),
				Line.new(Speaker.OPS, "Well. That’s one neighbour met. All four Lances accounted for."),
			]
	var lines: Array[Line] = [
		Line.new(Speaker.FUGITIVE, "All right! I give up! Tell them I came quietly!", Face.ALARMED, &"eject"),
		Line.new(Speaker.FUGITIVE, "You’re not the police. What are you?", Face.CRESTFALLEN),
		Line.new(Speaker.FUGITIVE, "Did my mother send you?", Face.CRESTFALLEN),
		Line.new(Speaker.FUGITIVE, "It’s her ship. She’s going to kill me.", Face.CRESTFALLEN),
	]
	if result == Ending.BOTH:
		lines.append(Line.new(Speaker.OPS, "Both pods aboard. Three Lances left. Somebody ask him for directions."))
	else:
		lines.append(Line.new(Speaker.OPS, "Bring him in. And ask about the directions."))
	return lines
