class_name SessionLog
extends Logger
## Owns a local JSONL session. Godot may deliver errors on any thread.

const FOLDER := "user://logs/sessions"
const KEEP := 20
const ERROR_LIMIT := 200
const ORDER_FIELDS := ["tick", "turn", "thrust", "missile", "beam", "hyperspace", "transfer"]

var _file: FileAccess
var _mutex := Mutex.new()
var _writing := false
var _registered := false
var _errors := 0
var _round := 0
var _tick := 0
var _in_round := false
var _orders: Dictionary[String, Array] = {}
var _last_orders: Dictionary[String, Array] = {}
var _names := PackedStringArray()
# Keep Godot's resource paths, but drop machine paths from free-form diagnostics.
var _paths := RegEx.create_from_string(r"""(?<![\w.:/])(?:file:/+|[A-Za-z]:/|/+)[^\r\n"'<>]*""")


func start() -> void:
	for key: String in ["USER", "USERNAME", "LOGNAME", "HOME", "USERPROFILE"]:
		var account := OS.get_environment(key).replace("\\", "/").trim_suffix("/").get_file()
		if not account.is_empty() and account not in _names:
			_names.append(account)
	if DirAccess.make_dir_recursive_absolute(FOLDER) != OK:
		_warn_unavailable()
		return
	var stamp := int(Time.get_unix_time_from_system() * 1000.0)
	var name := "session-%013d-%010d.jsonl" % [stamp, randi()]
	_file = FileAccess.open(FOLDER.path_join(name), FileAccess.WRITE)
	if _file == null:
		_warn_unavailable()
		return
	_prune(name)
	OS.add_logger(self)
	_registered = true


func stop() -> void:
	if _registered:
		OS.remove_logger(self)
		_registered = false
	_mutex.lock()
	_write("session.end", {}, "INFO")
	_file = null
	_mutex.unlock()


func begin_round(details: Dictionary) -> void:
	_last_orders.clear()
	_mutex.lock()
	_round += 1
	_tick = 0
	_in_round = true
	_write("round.start", details, "INFO")
	_mutex.unlock()


func advance() -> int:
	_mutex.lock()
	_tick += 1
	_mutex.unlock()
	return _tick


func end_round(details: Dictionary) -> void:
	flush_orders()
	_mutex.lock()
	if _in_round:
		_write("round.end", details, "INFO")
		_in_round = false
	_mutex.unlock()


func event(kind: String, details: Dictionary = {}, severity: String = "INFO") -> bool:
	_mutex.lock()
	_write(kind, details, severity)
	var written := _file != null
	_mutex.unlock()
	return written


## Only the match thread touches order batches.
func capture_orders(ship: String, orders: Orders) -> void:
	var values := [orders.turn, orders.thrust, orders.missile, orders.beam, orders.hyperspace, orders.transfer]
	if _last_orders.has(ship) and _last_orders[ship] == values:
		return
	_last_orders[ship] = values
	if not _orders.has(ship):
		_orders[ship] = []
	_orders[ship].append([_tick] + values)


func flush_orders() -> void:
	for ship: String in _orders:
		event("ship.orders", {"ship": ship, "changes": _orders[ship]}, "DEBUG")
	_orders.clear()


func checkpoint(states: Array) -> void:
	flush_orders()
	event("round.checksum", {"checksum": JSON.stringify(states, "", true, true).sha256_text()}, "DEBUG")


func safe_text(text: String) -> String:
	_mutex.lock()
	var safe := _paths.sub(text.replace("\\", "/"), "<path>", true)
	for account in _names:
		safe = safe.replacen(account, "<user>")
	_mutex.unlock()
	return safe


func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool,
		error_type: int, traces: Array[ScriptBacktrace]) -> void:
	_mutex.lock()
	if not _writing and _file != null and _errors < ERROR_LIMIT:
		_errors += 1
		for trace in traces:
			if trace.get_frame_count() > 0:
				file = trace.get_frame_file(0)
				line = trace.get_frame_line(0)
				break
		var text := rationale if not rationale.is_empty() else code
		_write("godot.error", {"message": safe_text(text), "file": safe_text(file.replace("\\", "/").get_file()),
			"line": line}, "WARN" if error_type == ERROR_TYPE_WARNING else "ERROR")
	_mutex.unlock()


func _write(kind: String, details: Dictionary, severity: String) -> void:
	if _file == null or _writing:
		return
	_writing = true
	var msec := int(Time.get_unix_time_from_system() * 1000.0)
	var row := {"time": "%s.%03d+00:00" % [Time.get_datetime_string_from_unix_time(floori(msec / 1000.0)),
		posmod(msec, 1000)], "severity": severity, "event": kind}
	if _in_round:
		row.merge({"round": _round, "tick": _tick})
	row.merge(details)
	var written := _file.store_line(JSON.stringify(row, "", true, true))
	_file.flush()
	if not written or _file.get_error() != OK:
		_file = null
		_warn_unavailable.call_deferred()  # The warning must be outside the writer and its mutex.
	_writing = false


func _prune(current: String) -> void:
	var folder := DirAccess.open(FOLDER)
	if folder == null:
		return
	var sessions: Array[String] = []
	for name in folder.get_files():
		var parts := name.get_basename().split("-")
		if name != current and name.ends_with(".jsonl") and parts.size() == 3 and parts[0] == "session" \
				and parts[1].is_valid_int() and parts[2].is_valid_int():
			sessions.append(name)
	for i in maxi(0, sessions.size() - KEEP + 1):
		if folder.remove(sessions[i]) != OK:
			push_warning("Could not remove an old Slopwar session log.")
			break


func _warn_unavailable() -> void:
	push_warning("Could not write the Slopwar session log.")
