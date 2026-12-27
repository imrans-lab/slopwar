class_name SessionLog
extends Logger
## Owns a local JSONL session. Godot may deliver errors on any thread.

const FOLDER := "user://logs/sessions"
const KEEP := 20
const MAX_BYTES := 100_000_000
const ERROR_LIMIT := 200
const STALL_USEC := 80_000
const ORDER_FIELDS: Array[String] = ["tick", "turn", "thrust", "torpedo_presses", "torpedo_held", "beam",
	"hyperspace", "transfer", "assisted_torpedo", "assisted_beam"]

var _file: FileAccess
var _mutex := Mutex.new()
var _writing := false
var _registered := false
var _errors := 0
var _round := 0
var _tick := 0
var _in_round := false
var _longest_frame_usec := 0
var _last_flush_usec := 0
var _orders: Dictionary[String, Array] = {}
var _last_orders: Dictionary[String, Array] = {}
var _names := PackedStringArray()
# Keep Godot's resource paths, but drop machine paths from free-form diagnostics.
var _paths := RegEx.create_from_string(r"""(?:res|user)://[^\s"<>:;,]*(*SKIP)(*F)|""" +
	r"""(?:(?i:file:)/+|(?<!\w)[A-Za-z]:/|/+)(?:(?![ \t]?(?:res|user)://)[^\r\n])*""")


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
	_longest_frame_usec = 0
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
	var values: Array = [orders.turn, orders.thrust, orders.torpedo_presses, orders.torpedo_held, orders.beam,
		orders.hyperspace, orders.transfer, orders.assisted_torpedo, orders.assisted_beam]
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


func note_frame(elapsed_usec: int) -> void:
	_longest_frame_usec = maxi(_longest_frame_usec, elapsed_usec)
	if elapsed_usec <= STALL_USEC:
		return
	var physics_ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var process_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_mutex.lock()
	_write("frame.stall", {"frame_ms": elapsed_usec / 1000.0, "physics_ms": physics_ms,
		"process_ms": process_ms, "last_flush_ms": _last_flush_usec / 1000.0}, "WARN", false)
	_mutex.unlock()


func checkpoint(states: Array[Array], ships: Array[Dictionary]) -> void:
	flush_orders()
	# The longest frame measured since the previous checkpoint line.
	event("round.checksum", {"checksum": JSON.stringify(states, "", true, true).sha256_text(),
		"fps": Engine.get_frames_per_second(), "longest_frame_ms": _longest_frame_usec / 1000.0, "ships": ships}, "DEBUG")
	_longest_frame_usec = 0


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


func _write(kind: String, details: Dictionary, severity: String, flush_on_write: bool = true) -> void:
	if _file == null or _writing:
		return
	_writing = true
	var msec := int(Time.get_unix_time_from_system() * 1000.0)
	var row := {"time": "%s.%03d+00:00" % [Time.get_datetime_string_from_unix_time(floori(msec / 1000.0)),
		posmod(msec, 1000)], "severity": severity, "event": kind}
	if _in_round:
		row.merge({"round": _round, "tick": _tick})
	row.merge(details)
	var written := _file.store_line(JSON.stringify(row, "", false, true))
	if flush_on_write:
		var flush_started := Time.get_ticks_usec()
		_file.flush()
		_last_flush_usec = Time.get_ticks_usec() - flush_started
	if not written or _file.get_error() != OK:
		_file = null
		_warn_unavailable.call_deferred()  # The warning must be outside the writer and its mutex.
	_writing = false


func _prune(current: String) -> void:
	var folder := DirAccess.open(FOLDER)
	if folder == null:
		return
	var filename := RegEx.create_from_string(r"\Asession-[0-9]{13}-[0-9]{10}\.jsonl\z")
	var sessions: Dictionary[String, int] = {}
	var bytes := 0
	for name in folder.get_files():
		if name != current and filename.search(name) != null and not folder.is_link(name):
			var size := FileAccess.get_size(FOLDER.path_join(name))
			if size >= 0:
				sessions[name] = size
				bytes += size
	for name: String in sessions.keys():
		if sessions.size() < KEEP and (bytes < MAX_BYTES or sessions.size() == 1):
			break
		if folder.remove(name) != OK:
			push_warning("Could not remove an old Slopwar session log.")
			break
		bytes -= sessions[name]
		sessions.erase(name)


func _warn_unavailable() -> void:
	push_warning("Could not write the Slopwar session log.")
