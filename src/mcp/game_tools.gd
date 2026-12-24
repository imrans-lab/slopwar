extends RefCounted
## The tools exposed by the game. Snapshot data arrives from the scene.

const STATUS := "match_status"
const TOOLS: Array[Dictionary] = [{
	"name": STATUS,
	"description": "Read the lobby or match status, score, round, pilots and ship resources.",
	"inputSchema": {"type": "object", "properties": {}, "additionalProperties": false},
	"annotations": {"readOnlyHint": true},
}]


static func status(snapshot: Dictionary) -> Dictionary:
	return {"content": [{"type": "text", "text": JSON.stringify(snapshot)}], "structuredContent": snapshot}
