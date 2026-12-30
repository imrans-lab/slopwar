class_name EnergyPanel
extends Control
## One ship's shield and energy bars, with arrows while energy moves between them.

@export var title := ""
@export var tint := Color.WHITE
var _ship: ShipState
var _note := ""
var _blink := 0.0
var _assisted := false


## `rate` is how fast the ship's time runs, and `now` drives the blinking.
func show_ship(ship: ShipState, rate: float, now: float) -> void:
	_ship = ship
	_blink = now
	if ship.is_dead:
		_note = "Past the horizon" if ship.is_falling else "Destroyed"
	elif ship.jump.is_away() or ship.jump.phase == ShipState.JumpState.Phase.EXIT_OPEN:
		_note = "In hyperspace"
	else:
		_note = "Time %d%%" % roundi(rate * 100.0)
	queue_redraw()


func show_copilot(active: bool) -> void:
	if _assisted != active:
		_assisted = active
		queue_redraw()


func _draw() -> void:
	if _ship == null:
		return
	var font := get_theme_default_font()
	var heading := "%s · %s" % [title, ShipProfile.NAMES[_ship.profile.kind]]
	var heading_width := font.get_string_size(heading, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	var note_width := font.get_string_size(_note, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	var heading_size := clampi(floori(26.0 * (size.x - note_width - 12.0) / heading_width), 18, 26)
	draw_string(font, Vector2(0, 24), heading, HORIZONTAL_ALIGNMENT_LEFT, -1, heading_size, tint)
	draw_string(font, Vector2(size.x - note_width, 24), _note, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(tint, 0.8))
	if _assisted:
		draw_string(font, Vector2(26, 114), "Co-pilot", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, tint)
	var low := _ship.shield < ShipState.LOW_SHIELD
	var alarm := low and fmod(_blink, 0.6) < 0.3
	_bar(font, 40.0, "S", _ship.shield, Color(1.0, 0.2, 0.15) if alarm else Color(0.4, 0.75, 1.0))
	_bar(font, 72.0, "E", _ship.energy, Color(1.0, 0.82, 0.3))
	for i in _ship.profile.torpedo_rack:
		var at := Vector2(size.x - 38.0 + (i % 4) * 10.0, 56.0 if i < 4 else 70.0)
		var colour := tint if i < _ship.torpedoes and not _ship.is_dead else Color(tint, 0.20)
		draw_rect(Rect2(at, Vector2(6.0, 6.0)), colour)
	var moving := 0 if _ship.is_dead else _ship.transferring
	if moving != 0 and fmod(_blink, 0.3) < 0.2:
		var tip := 50.0 if moving > 0 else 90.0
		var base := 86.0 if moving > 0 else 54.0
		draw_colored_polygon([Vector2(size.x + 22, tip), Vector2(size.x + 34, base), Vector2(size.x + 10, base)],
			Color(0.6, 1.0, 0.6))


func _bar(font: Font, y: float, letter: String, amount: float, colour: Color) -> void:
	draw_string(font, Vector2(0, y + 20), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, colour)
	var left := 26.0
	var wide := (size.x - left - 52.0) / 32.0
	for i in 32:  # Each block is two units.
		var lit := clampf(amount / ShipState.FULL_POOL * 32.0 - i, 0.0, 1.0)
		var place := Rect2(left + i * wide, y, wide - 2.0, 22.0)
		draw_rect(place, Color(colour, 0.13))
		if lit > 0.0:
			draw_rect(Rect2(place.position, Vector2(place.size.x * lit, 22.0)), colour)
