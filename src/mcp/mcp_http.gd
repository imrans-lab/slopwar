extends RefCounted
## Polls a small loopback HTTP server without blocking the game thread.

const Protocol := preload("res://src/mcp/mcp_protocol.gd")
const PORT := 19620
const BIND_HOST := "127.0.0.1"
const MAX_CLIENTS := 4
const CHUNK := 2048
const MAX_HEADER := 4096
const MAX_BODY := 16384
const DEADLINE_MS := 3000
const WAIT_MS := 45000
const HEARTBEAT_MS := 5000
const PHRASES := {200: "OK", 202: "Accepted", 400: "Bad Request", 403: "Forbidden", 404: "Not Found",
	405: "Method Not Allowed", 408: "Request Timeout", 411: "Length Required", 413: "Content Too Large",
	415: "Unsupported Media Type", 431: "Request Header Fields Too Large"}

var _server := TCPServer.new()
var _host := BIND_HOST + ":" + str(PORT)
var _clients: Array[Client] = []
var _tool: Callable
var _record: Callable
var _identity: Dictionary


func start(tool: Callable, record: Callable, identity: Dictionary) -> Error:
	_tool = tool
	_record = record
	_identity = identity
	return _server.listen(PORT, BIND_HOST)


func stop() -> void:
	_server.stop()
	for client in _clients:
		client.peer.disconnect_from_host()
	_clients.clear()


func address() -> String:
	return "http://" + _host + "/mcp"


func poll() -> void:
	var now := Time.get_ticks_msec()
	if _clients.size() < MAX_CLIENTS and _server.is_connection_available():
		var peer := _server.take_connection()
		if peer != null:
			_clients.append(Client.new(peer, now + DEADLINE_MS))
	for i in range(_clients.size() - 1, -1, -1):
		var client := _clients[i]
		if not _step(client, now):
			client.peer.disconnect_from_host()
			_clients.remove_at(i)


func _step(client: Client, now: int) -> bool:
	if client.peer.poll() != OK or client.peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return false
	if now >= client.deadline:
		if not client.output.is_empty() or not client.wait.is_empty():
			return false
		_refuse(client, 408, "Request timed out")
		client.deadline = now + DEADLINE_MS
	if client.output.is_empty():
		if not client.wait.is_empty(): _wait_step(client, now)
		elif not _read(client): return false
	if client.output.is_empty():
		return true
	var written := client.peer.put_partial_data(client.output.slice(client.sent, client.sent + CHUNK))
	var count: int = written[1]
	client.sent += count
	if written[0] != OK: return false
	if client.sent < client.output.size(): return true
	if client.wait.is_empty(): return false
	if client.wait_finished:
		if not client.report.is_empty(): _tool.call("round_reported", client.report)
		return false
	client.output.clear()
	client.sent = 0
	return true


func _read(client: Client) -> bool:
	var available := mini(client.peer.get_available_bytes(), CHUNK)
	if available == 0:
		return true
	var received := client.peer.get_partial_data(available)
	if received[0] != OK:
		return false
	var bytes: PackedByteArray = received[1]
	client.input.append_array(bytes)
	if client.body_at < 0:
		var at := client.input.get_string_from_ascii().find("\r\n\r\n")
		if (at < 0 and client.input.size() > MAX_HEADER) or at >= MAX_HEADER:
			_refuse(client, 431, "Headers are too large")
		elif at >= 0:
			_header(client, at)
	if not client.output.is_empty() or client.body_at < 0 or client.input.size() < client.body_at + client.length:
		return true
	if client.input.size() != client.body_at + client.length:
		_refuse(client, 400, "Unexpected data after request body")
		return true
	var reply := Protocol.respond(client.headers, client.input.slice(client.body_at), _tool, _identity)
	if reply.has("wait"):
		var wait: Dictionary = reply["wait"]
		_begin_wait(client, wait)
		return true
	var status: int = reply["status"]
	var payload: Dictionary = reply["body"]
	var reason: String = reply["reason"]
	var method: String = reply.get("method", "")
	_reply(client, status, payload, reason, method)
	return true


func _begin_wait(client: Client, wait: Dictionary) -> void:
	for other in _clients:
		if not other.wait.is_empty():
			var reply := Protocol.round_reply(wait, {"error": "A client is already waiting for the round"}, _identity)
			var body: Dictionary = reply["body"]
			_reply(client, 200, body, "Another wait is active", "tools/call")
			return
	var now := Time.get_ticks_msec()
	client.wait = wait
	client.deadline = now + WAIT_MS + DEADLINE_MS
	client.heartbeat = now + HEARTBEAT_MS
	client.output = ("HTTP/1.1 200 OK\r\nConnection: close\r\nContent-Type: text/event-stream\r\n\r\n").to_ascii_buffer()
	client.input.clear()
	_record.call("tools/call", 200, "Waiting for round")


func _wait_step(client: Client, now: int) -> void:
	var report: Dictionary = _tool.call("round_result", {})
	if not report.is_empty() or now >= client.deadline - DEADLINE_MS:
		client.report = report
		client.wait_finished = true
		var data := {"state": "still playing"} if report.is_empty() else report
		var reply := Protocol.round_reply(client.wait, data, _identity)
		client.output = ("data: %s\n\n" % JSON.stringify(reply["body"])).to_utf8_buffer()
	elif now >= client.heartbeat:
		client.heartbeat = now + HEARTBEAT_MS
		var token: Variant = client.wait.get("token")
		client.output = ": waiting\n\n".to_ascii_buffer()
		if token is String or token is int:
			var elapsed := WAIT_MS - (client.deadline - DEADLINE_MS - now)
			var message := {"jsonrpc": "2.0", "method": "notifications/progress",
				"params": {"progressToken": token, "progress": elapsed / 1000.0, "total": WAIT_MS / 1000.0}}
			client.output.append_array(("data: %s\n\n" % JSON.stringify(message)).to_utf8_buffer())


func _header(client: Client, at: int) -> void:
	var raw := client.input.slice(0, at)
	for byte in raw:
		if (byte < 32 and byte != 9 and byte != 10 and byte != 13) or byte > 126:
			_refuse(client, 400, "Invalid header characters")
			return
	var lines := raw.get_string_from_ascii().split("\r\n")
	var request := lines[0].split(" ")
	if request.size() != 3 or request[2] != "HTTP/1.1":
		_refuse(client, 400, "Invalid HTTP request line")
		return
	for i in range(1, lines.size()):
		var pair := lines[i].split(":", true, 1)
		var name := pair[0].to_lower()
		if pair.size() != 2 or name.is_empty() or name.contains(" ") or name.contains("\t") \
				or client.headers.has(name):
			_refuse(client, 400, "Invalid or duplicate header")
			return
		client.headers[name] = pair[1].strip_edges()
	var headers := client.headers
	var origin := "http://" + _host
	if headers.get("host") != _host or headers.get("origin", origin) != origin:
		_refuse(client, 403, "Host or Origin is not local")
	elif request[1] != "/mcp":
		_refuse(client, 404, "Endpoint not found")
	elif request[0] != "POST":
		_refuse(client, 405, "Use POST")
	elif headers.has("transfer-encoding"):
		_refuse(client, 400, "Expected Content-Length framing")
	elif not headers.has("content-length"):
		_refuse(client, 411, "Content-Length is required")
	else:
		var length := headers["content-length"]
		if length.is_empty() or not length.is_valid_int() or length.begins_with("-") or length.begins_with("+"):
			_refuse(client, 400, "Invalid Content-Length")
		elif length.length() > 8 or int(length) > MAX_BODY:
			_refuse(client, 413, "Request body is too large")
		elif str(headers.get("content-type", "")).get_slice(";", 0).strip_edges().to_lower() != "application/json":
			_refuse(client, 415, "Expected application/json")
		else:
			client.body_at = at + 4
			client.length = int(length)


func _refuse(client: Client, status: int, reason: String) -> void:
	_reply(client, status, {"error": reason}, reason)


func _reply(client: Client, status: int, payload: Dictionary, reason: String, method: String = "") -> void:
	var body := PackedByteArray() if status == 202 else JSON.stringify(payload).to_utf8_buffer()
	var headers := "HTTP/1.1 %d %s\r\nConnection: close\r\nContent-Type: application/json\r\nContent-Length: %d\r\n" \
		% [status, PHRASES[status], body.size()]
	if status == 405:
		headers += "Allow: POST\r\n"
	client.output = (headers + "\r\n").to_ascii_buffer()
	client.output.append_array(body)
	if method not in ["server/discover", "tools/list", "tools/call", "initialize", "notifications/initialized", "ping"]:
		method = "unknown"
	_record.call(method, status, reason)


class Client:
	var peer: StreamPeerTCP
	var deadline: int
	var input := PackedByteArray()
	var output := PackedByteArray()
	var headers: Dictionary[String, String] = {}
	var body_at := -1
	var length := 0
	var sent := 0
	var wait: Dictionary = {}
	var heartbeat := 0
	var wait_finished := false
	var report: Dictionary = {}

	func _init(connection: StreamPeerTCP, until: int) -> void:
		peer = connection
		deadline = until
