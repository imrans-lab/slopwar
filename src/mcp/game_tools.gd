extends RefCounted
## The tools exposed by the game. Snapshot data arrives from the scene.

const STATUS := "match_status"
const SET_ROBOT := "set_robot"
const SET_COPILOT := "set_copilot"
const WAIT := "wait_for_round_end"
const SHIPS: Array[String] = ["a", "b"]
const REQUIRED_SHIP: Array[String] = ["ship"]

static var catalog: Array[Dictionary] = [{
	"name": STATUS,
	"description": "Read the lobby or match status, score, round, pilots and ship resources.",
	"inputSchema": {"type": "object", "properties": {}, "additionalProperties": false},
	"annotations": {"readOnlyHint": true},
}, {
	"name": SET_ROBOT,
	"description": "Change a robot's dials at any time, including during a round. Choosing a level resets its dials. "
		+ "Robots can be seated only on the start screen. A person starts the match once both ships are filled.",
	"inputSchema": {"type": "object", "required": REQUIRED_SHIP, "additionalProperties": false, "properties": {
		"ship": {"type": "string", "enum": SHIPS}, "level": {"type": "string", "enum": RobotProfile.NAMES},
		"dials": {"type": "object", "additionalProperties": false, "properties": {
			"weapon": {"type": "string", "enum": RobotProfile.WEAPONS, "description": "Which weapons the robot can fire."},
			"fire_pause": {"type": "array", "minItems": 2, "maxItems": 2,
				"description": "Shortest and longest wait after a beam or a torpedo burst, in ticks (120 per second).",
				"items": {"type": "integer", "minimum": RobotProfile.MIN_PAUSE, "maximum": RobotProfile.MAX_PAUSE}},
			"distance": _number("distance", "Stops closing in at this distance from the enemy, in field units."),
			"hole_margin": _number("hole_margin", "Climbs away if it would coast this close to the hole's centre, in field units."),
			"energy_reserve": _number("energy_reserve", "How much energy to keep in reserve when the shield is low, in energy units."),
			"shield_goal": _number("shield_goal", "How far to refill the shield, in shield units."),
			"jump_below": _number("jump_below", "Below this many shield units, jumps away from incoming torpedoes. Zero disables this."),
			"dodge": {"type": "boolean", "description": "Use thrust to sidestep incoming torpedoes."}}}}},
}, {
	"name": SET_COPILOT,
	"description": "Set standing orders for a human ship whose player enabled Co-pilot against a robot. "
		+ "Only supplied fields change. The player controls steering, jumping and their own triggers.",
	"inputSchema": {"type": "object", "required": REQUIRED_SHIP, "additionalProperties": false, "properties": {
		"ship": {"type": "string", "enum": SHIPS},
		"shield_goal": _number("shield_goal", "Refills the shield to this value when it falls more than 4 below it, while energy allows."),
		"energy_reserve": _number("energy_reserve", "Energy to keep in reserve. Assisted shots and refills always leave enough energy to jump."),
		"torpedo": {"type": "string", "enum": CoPilot.FIRE_MODES},
		"beam": {"type": "string", "enum": CoPilot.FIRE_MODES},
	}},
}, {
	"name": WAIT,
	"description": "Wait up to 45 seconds for the round verdict. Call again if it returns still playing. "
		+ "Seconds is the round length. Shots are what each ship fired and hits are what it landed on the other ship. "
		+ "The match continues until a person ends it.",
	"inputSchema": {"type": "object", "properties": {}, "additionalProperties": false},
}]


static func _number(dial: String, description: String) -> Dictionary:
	var bounds := RobotProfile.dial_bounds(dial)
	return {"type": "number", "description": description, "minimum": bounds[0], "maximum": bounds[1]}


static func result(data: Dictionary) -> Dictionary:
	var failed := data.has("error")
	var content: Array[Dictionary] = [{"type": "text", "text": data["error"] if failed else JSON.stringify(data)}]
	return {"content": content, "isError": true} if failed else {"content": content, "structuredContent": data}
