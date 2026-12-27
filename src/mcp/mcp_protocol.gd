extends RefCounted
## MCP request and response rules, independent of sockets.

const Tools := preload("res://src/mcp/game_tools.gd")
const VERSION := "2026-07-28"
const LEGACY_VERSION := "2025-06-18"
const META := "io.modelcontextprotocol/"


static func respond(headers: Dictionary[String, String], body: PackedByteArray, tool: Callable,
		identity: Dictionary) -> Dictionary:
	var json := JSON.new()
	var source := body.get_string_from_utf8()
	if source.to_utf8_buffer() != body or json.parse(source) != OK:
		return failure(400, -32700, "Invalid JSON")
	if not json.data is Dictionary:
		return failure(400, -32600, "Expected one JSON-RPC request")
	var request: Dictionary = json.data
	var raw_method: Variant = request.get("method")
	var method: String = raw_method if raw_method is String else ""
	var reply := _dispatch(headers, request, method, tool, identity)
	reply["method"] = method
	return reply


static func _dispatch(headers: Dictionary[String, String], request: Dictionary, method: String, tool: Callable,
		identity: Dictionary) -> Dictionary:
	var id: Variant = _integer_id(request.get("id"))
	if request.get("jsonrpc") != "2.0" or method.is_empty() \
			or (request.has("id") and not (id is int or id is String)):
		return failure(400, -32600, "Invalid JSON-RPC request")
	var raw_params: Variant = request.get("params", {})
	if not raw_params is Dictionary:
		return failure(400, -32602, "Expected an object in params", id)
	var params: Dictionary = raw_params
	var raw_meta: Variant = params.get("_meta", {})
	var meta: Dictionary = raw_meta if raw_meta is Dictionary else {}
	var legacy: bool = not headers.has("mcp-method") and not meta.has(META + "protocolVersion") \
		and (headers.get("mcp-protocol-version") == LEGACY_VERSION \
		or (method == "initialize" and not headers.has("mcp-protocol-version")))
	if legacy:
		if method == "initialize" and id != null and params.get("protocolVersion") is String \
				and params.get("capabilities") is Dictionary and params.get("clientInfo") is Dictionary:
			return _result(method, id, {"protocolVersion": LEGACY_VERSION, "capabilities": {"tools": {}}, "serverInfo": identity})
		if method == "notifications/initialized" and id == null:
			return {"status": 202, "body": {}, "reason": "", "method": method}
		if method == "ping" and id != null:
			return _result(method, id, {})
	else:
		var error := _modern_error(headers, method, params, meta, id)
		if not error.is_empty():
			return error
	if method not in ["server/discover", "tools/list", "tools/call"] or (legacy and method == "server/discover"):
		return failure(404, -32601, "Method not found", id)
	if id == null:
		return failure(400, -32600, "Expected a request ID")
	var result: Dictionary
	match method:
		"server/discover":
			result = {"supportedVersions": [VERSION], "capabilities": {"tools": {}}, "ttlMs": 0, "cacheScope": "private"}
		"tools/list":
			result = {"tools": Tools.catalog}
			if not legacy:
				result["ttlMs"] = 0
				result["cacheScope"] = "private"
		"tools/call":
			var name: Variant = params.get("name")
			var raw_arguments: Variant = params.get("arguments", {})
			if name not in [Tools.STATUS, Tools.SET_ROBOT, Tools.SET_COPILOT, Tools.WAIT]:
				return failure(400, -32602, "Unknown tool", id)
			if not raw_arguments is Dictionary:
				return failure(400, -32602, "arguments must be an object", id)
			var arguments: Dictionary = raw_arguments
			if name not in [Tools.SET_ROBOT, Tools.SET_COPILOT] and not arguments.is_empty():
				return failure(400, -32602, "This tool takes no arguments", id)
			if name == Tools.WAIT:
				return {"wait": {"id": id, "legacy": legacy, "token": _integer_id(meta.get("progressToken"))}}
			var current: Dictionary = tool.call(name, arguments)
			result = Tools.result(current)
	return _complete(method, id, result, legacy, identity)


static func round_reply(wait: Dictionary, data: Dictionary, identity: Dictionary) -> Dictionary:
	var legacy: bool = wait["legacy"]
	return _complete("tools/call", wait["id"], Tools.result(data), legacy, identity)


static func _complete(method: String, id: Variant, result: Dictionary, legacy: bool, identity: Dictionary) -> Dictionary:
	if not legacy:
		result["resultType"] = "complete"
		result["_meta"] = {META + "serverInfo": identity}
	return _result(method, id, result)


static func _modern_error(headers: Dictionary[String, String], method: String, params: Dictionary,
		meta: Dictionary, id: Variant) -> Dictionary:
	var version: Variant = meta.get(META + "protocolVersion")
	var name_header: String = headers.get("mcp-name", "")
	if not version is String or headers.get("mcp-protocol-version") != version or headers.get("mcp-method") != method \
			or (method == "tools/call" and (not headers.has("mcp-name") or not params.get("name") is String \
			or _header_name(name_header) != params["name"])):
		return failure(400, -32020, "Missing or mismatched MCP headers", id)
	if not meta.get(META + "clientCapabilities") is Dictionary:
		return failure(400, -32602, "Expected clientCapabilities", id)
	if version != VERSION:
		return failure(400, -32022, "Unsupported protocol version", id,
			{"supported": [VERSION], "requested": version})
	return {}


static func _result(method: String, id: Variant, result: Dictionary) -> Dictionary:
	return {"status": 200, "body": {"jsonrpc": "2.0", "id": id, "result": result}, "reason": "", "method": method}


static func _header_name(value: String) -> String:
	if value.begins_with("=?base64?") and value.ends_with("?="):
		return Marshalls.base64_to_utf8(value.substr(9, value.length() - 11))
	return value


static func _integer_id(value: Variant) -> Variant:
	if value is float:
		var number: float = value
		if absf(number) <= 9_007_199_254_740_991.0 and number == floorf(number):
			return int(number)
	return value


static func failure(status: int, code: int, reason: String, id: Variant = null, data: Dictionary = {}) -> Dictionary:
	var error := {"code": code, "message": reason}
	if not data.is_empty():
		error["data"] = data
	return {"status": status, "body": {"jsonrpc": "2.0", "id": id, "error": error}, "reason": reason}
