extends RefCounted
## Stateless MCP 2026-07-28 requests and responses, independent of sockets.

const Tools := preload("res://src/mcp/game_tools.gd")
const VERSION := "2026-07-28"
const META := "io.modelcontextprotocol/"


static func respond(headers: Dictionary[String, String], body: PackedByteArray, snapshot: Callable,
		identity: Dictionary) -> Dictionary:
	var json := JSON.new()
	var source := body.get_string_from_utf8()
	if source.to_utf8_buffer() != body or json.parse(source) != OK:
		return failure(400, -32700, "Invalid JSON")
	if not json.data is Dictionary:
		return failure(400, -32600, "Expected one JSON-RPC request")
	var request: Dictionary = json.data
	var id: Variant = request.get("id")
	if id is float:
		var number: float = id
		if absf(number) <= 9_007_199_254_740_991.0 and number == floorf(number):
			id = int(number)
	var raw_method: Variant = request.get("method")
	if request.get("jsonrpc") != "2.0" or not raw_method is String or raw_method == "" \
			or (request.has("id") and not (id is int or id is String)):
		return failure(400, -32600, "Invalid JSON-RPC request")
	var method: String = raw_method
	var raw_params: Variant = request.get("params", {})
	if not raw_params is Dictionary:
		return failure(400, -32602, "Expected an object in params", id)
	var params: Dictionary = raw_params
	var raw_meta: Variant = params.get("_meta", {})
	if not raw_meta is Dictionary:
		return failure(400, -32602, "Expected an object in _meta", id)
	var meta: Dictionary = raw_meta
	var version: Variant = meta.get(META + "protocolVersion")
	if not headers.has("mcp-protocol-version") or headers.get("mcp-method") != method:
		return failure(400, -32020, "Missing or mismatched MCP headers", id)
	if not version is String or not meta.get(META + "clientCapabilities") is Dictionary:
		return failure(400, -32602, "Expected protocolVersion and clientCapabilities", id)
	var name_header: String = headers.get("mcp-name", "")
	if headers["mcp-protocol-version"] != version \
			or (method == "tools/call" and (not headers.has("mcp-name") or not params.get("name") is String \
			or _header_name(name_header) != params["name"])):
		return failure(400, -32020, "Missing or mismatched MCP headers", id)
	if version != VERSION:
		return failure(400, -32022, "Unsupported protocol version", id,
			{"supported": [VERSION], "requested": version})
	if method not in ["server/discover", "tools/list", "tools/call"]:
		return failure(404, -32601, "Method not found", id)
	if id == null:
		return failure(400, -32600, "Expected a request ID")
	var result: Dictionary
	match method:
		"server/discover":
			result = {"supportedVersions": [VERSION], "capabilities": {"tools": {}}, "ttlMs": 0, "cacheScope": "private"}
		"tools/list":
			result = {"tools": Tools.TOOLS}
		"tools/call":
			if params["name"] != Tools.STATUS or params.get("arguments", {}) != {}:
				return failure(400, -32602, "Use match_status with no arguments", id)
			var current: Dictionary = snapshot.call()
			result = Tools.status(current)
	result["resultType"] = "complete"
	result["_meta"] = {META + "serverInfo": identity}
	return {"status": 200, "body": {"jsonrpc": "2.0", "id": id, "result": result}, "reason": ""}


static func _header_name(value: String) -> String:
	if value.begins_with("=?base64?") and value.ends_with("?="):
		return Marshalls.base64_to_utf8(value.substr(9, value.length() - 11))
	return value


static func failure(status: int, code: int, reason: String, id: Variant = null, data: Dictionary = {}) -> Dictionary:
	var error := {"code": code, "message": reason}
	if not data.is_empty():
		error["data"] = data
	return {"status": status, "body": {"jsonrpc": "2.0", "id": id, "error": error}, "reason": reason}
