extends RefCounted
## The tools exposed by the game. Snapshot data arrives from the scene.

const STATUS := "match_status"
const SET_ROBOT := "set_robot"
const WAIT := "wait_for_round_end"
const SHIPS: Array[String] = ["a", "b"]
const REQUIRED_SHIP: Array[String] = ["ship"]
const TOOLS: Array[Dictionary] = [{
	"name": STATUS,
	"description": "Read the lobby or match status, score, round, pilots and ship resources.",
	"inputSchema": {"type": "object", "properties": {}, "additionalProperties": false},
	"annotations": {"readOnlyHint": true},
}, {
	"name": SET_ROBOT,
	"description": "Change a robot's level or dials. Robots can be seated only in the lobby. Seating the second ship starts the match.",
	"inputSchema": {"type": "object", "required": REQUIRED_SHIP, "additionalProperties": false, "properties": {
		"ship": {"type": "string", "enum": SHIPS}, "level": {"type": "string", "enum": RobotProfile.NAMES},
		"dials": {"type": "object", "additionalProperties": false, "properties": {
			"weapon": {"type": "string", "enum": RobotProfile.WEAPONS},
			"fire_pause": {"type": "array", "items": {"type": "integer"}, "minItems": 2, "maxItems": 2},
			"distance": {"type": "number"}, "hole_margin": {"type": "number"}, "energy_reserve": {"type": "number"},
			"shield_goal": {"type": "number"}, "jump_below": {"type": "number"}, "dodge": {"type": "boolean"}}}}},
}, {
	"name": WAIT,
	"description": "Wait up to 45 seconds for the round verdict and each ship's combat summary.",
	"inputSchema": {"type": "object", "properties": {}, "additionalProperties": false},
}]


static func result(data: Dictionary) -> Dictionary:
	var failed := data.has("error")
	var content: Array[Dictionary] = [{"type": "text", "text": data["error"] if failed else JSON.stringify(data)}]
	return {"content": content, "isError": true} if failed else {"content": content, "structuredContent": data}
