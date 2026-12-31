class_name OverworldMap
extends Node2D
## The map's view. The fleet's position, knowledge and routes are supplied by the campaign.

const GOLD := Color("#ffce93")
const RIM := Color("#aaceef")
const INK := Color("#f2f5ff")
const QUIET := Color("#aabed5")
const PLATE := Color("#0b1220")
const EDGE := Color("#47617a")
const SCAN_SIZE := Vector2(610, 168)
# Places keep their chart coordinates. The margins around them depend on which links are visible.
const FLEET_AT: Array[Vector2] = [
	Vector2(728, 314), Vector2(1242, 193), Vector2(1244, 694), Vector2(1153, 651),
	Vector2(339, 159), Vector2(1735, 280), Vector2(194, 514), Vector2(1750, 393),
]
const CURRENT_TITLE: Array[Vector2] = [
	Vector2(650, 606), Vector2(1242, 420), Vector2(1310, 892), Vector2(963, 817),
	Vector2(629, 273), Vector2(1351, 108), Vector2(299, 780), Vector2(1723, 642),
]
# Keys are current place and scanned neighbour. These are lettering positions, not routes.
const CAPTIONS: Dictionary[Vector2i, Vector2] = {
	Vector2i(0, 1): Vector2(937, 413), Vector2i(0, 4): Vector2(399, 84), Vector2i(0, 3): Vector2(383, 800),
	Vector2i(1, 0): Vector2(58, 383), Vector2i(1, 5): Vector2(915, 471),
	Vector2i(2, 3): Vector2(383, 800), Vector2i(2, 7): Vector2(940, 410),
	Vector2i(3, 0): Vector2(58, 383), Vector2i(3, 2): Vector2(917, 415), Vector2i(3, 6): Vector2(156, 773),
	Vector2i(4, 0): Vector2(788, 447), Vector2i(4, 6): Vector2(265, 773),
	Vector2i(5, 1): Vector2(572, 210), Vector2i(5, 7): Vector2(975, 462),
	Vector2i(6, 3): Vector2(929, 500), Vector2i(6, 4): Vector2(399, 199),
	Vector2i(7, 5): Vector2(915, 99), Vector2i(7, 2): Vector2(843, 415),
}
const MARK := 34.0
const PICTURES := {
	"miner": preload("res://assets/story/overworld/miner.webp"),
	"lance": preload("res://assets/story/overworld/lance.webp"),
	"garden": preload("res://assets/story/overworld/garden.webp"),
	"garden-drilled": preload("res://assets/story/overworld/garden-drilled.webp"),
	"gravel": preload("res://assets/story/overworld/gravel.webp"),
}

var _campaign: CampaignProgress
var _nearby: Array[int] = []
var _origin := -1
var _focus := -1
var _zoom := 0.0
var _scan := -1.0
var _caption_visible := true

@onready var _galaxy: GalaxyBackdrop = $Galaxy
@onready var _title: Label = $Title
@onready var _hint: Label = $Hint


func display(progress: CampaignProgress, focus: int, zoom: float, scan: float, clock: float) -> void:
	_campaign = progress
	if _origin != progress.star:
		_origin = progress.star
		_nearby = StarChart.neighbours(progress.star)
	_focus = focus
	_zoom = zoom
	_scan = scan
	_galaxy.frame(zoom, clock)
	_title.visible = _caption_visible and zoom < .57
	_hint.visible = _caption_visible and zoom >= .68
	queue_redraw()


func caption_visibility(enabled: bool) -> void:
	_caption_visible = enabled
	_hint.visible = enabled and _zoom >= .68
	_title.visible = enabled and _zoom < .57
	queue_redraw()


func _draw() -> void:
	if _campaign == null:
		return
	if _zoom < .79:
		var marker_alpha := 1.0 - smoothstep(.49, .79, _zoom)
		var mark := _galaxy.neighbourhood()
		draw_arc(mark, lerpf(14.0, 52.0, _zoom), 0.0, TAU, 48, Color(RIM, marker_alpha), 2.0, true)
		draw_line(mark + Vector2(-17, 0), mark + Vector2(17, 0), Color(RIM, marker_alpha), 2.0, true)
		draw_line(mark + Vector2(0, -17), mark + Vector2(0, 17), Color(RIM, marker_alpha), 2.0, true)
	if _zoom < .56:
		return
	var alpha := smoothstep(.56, .94, _zoom)
	var here := _point(_origin)
	for nearby in _nearby:
		var there := _point(nearby)
		var selected := nearby == _focus
		var ray := (there - here).normalized()
		var from := here + ray * MARK
		var to := there - ray * MARK
		draw_line(from, to, Color(PLATE, .92 * alpha), 10.0, true)
		draw_line(from, to, Color(GOLD if selected else RIM, (.99 if selected else .85) * alpha), 4.0 if selected else 3.2, true)
		if _scan >= 0.0:
			var wave := here.lerp(there, _scan)
			draw_circle(wave, 14.0, Color(RIM, .92 * alpha), false, 2.6, true)
	if _scan >= 0.0:
		draw_arc(here, _scan * 760.0 + 5.0, 0.0, TAU, 112, Color(RIM, .63 * (1.0 - _scan)), 3.0, true)
	for id in _campaign.chart.stars.size():
		_star(id, alpha)
	if _caption_visible and _zoom > .97:
		for id in _nearby:
			_scan_caption(id, Rect2(CAPTIONS[Vector2i(_origin, id)], SCAN_SIZE))
	if _caption_visible and _zoom >= .68:
		draw_rect(Rect2(0, 989, 1920, 91), Color(PLATE, .95 * alpha))
		draw_line(Vector2(72, 989), Vector2(1848, 989), Color(EDGE, alpha), 2.0, true)


func _point(id: int) -> Vector2:
	return _galaxy.neighbourhood().lerp(_campaign.chart.stars[id].at, smoothstep(.47, 1.0, _zoom))


func _star(id: int, alpha: float) -> void:
	var data := _campaign.chart.stars[id]
	var here := id == _origin
	var reachable := id in _nearby
	var visited := id in _campaign.visited
	var scanned := id in _campaign.scanned
	var route := here or reachable
	var at := _point(id)
	var strength := (1.0 if route else .40) * alpha
	var tint := data.tint if scanned or visited else RIM
	if data.kind == StarChart.Kind.SPACE:
		draw_arc(at, 20.0 if route else 8.0, 0.0, TAU, 36, Color(tint, strength), 2.7, true)
	else:
		_point_light(at, tint, strength, 1.45 if route else .60)
	if route:
		var focused := id == _focus
		draw_arc(at, MARK, 0.0, TAU, 56, Color(GOLD if focused else RIM, alpha * (.98 if focused else .82)), 3.3, true)
		if focused:
			for axis: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
				draw_line(at + axis * 42.0, at + axis * 55.0, Color(GOLD, alpha), 2.4, true)
	if here:
		var fleet := _galaxy.neighbourhood().lerp(FLEET_AT[id], smoothstep(.47, 1.0, _zoom))
		var ray := (fleet - at).normalized()
		if fleet.distance_to(at) > 128.0:
			draw_line(at + ray * 47.0, fleet - ray * 50.0, Color(RIM, .35 * alpha), 2.0, true)
		_fleet_icon(fleet, alpha)
	if not _caption_visible or _zoom <= .91:
		return
	if here:
		var title := CURRENT_TITLE[id]
		_centre_label(title + Vector2(0, -4), data.title, 44, INK)
		_centre_label(title + Vector2(0, 29), "%s  ·  Slow Harvest" % data.kind_name(), 27, RIM)
	elif visited and not reachable:
		_centre_label(at + Vector2(0, 38), data.title, 24, Color(INK, alpha * .65))
		_centre_label(at + Vector2(0, 64), data.kind_name(), 20, Color(QUIET, alpha * .68))


func _point_light(at: Vector2, tint: Color, alpha: float, size: float) -> void:
	for i in range(7, 0, -1):
		draw_circle(at, (4.0 + i * 4.0) * size, Color(tint, .038 * alpha), true, -1.0, true)
	for axis: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
		draw_line(at - axis * 25.0 * size, at + axis * 25.0 * size, Color(tint, .63 * alpha), 1.8, true)
	draw_circle(at, 6.4 * size, Color(tint, .92 * alpha), true, -1.0, true)
	draw_circle(at, 3.5 * size, Color(tint.lerp(Color.WHITE, .93), alpha), true, -1.0, true)


func _fleet_icon(at: Vector2, alpha: float) -> void:
	_picture(PICTURES["miner"] as Texture2D, at, Vector2(205, 50), alpha)
	for i in _campaign.lances_left:
		# StoryFleet keeps the ships furthest aft when the fleet is down to its last pair.
		var slot := CampaignProgress.ESCORTS - 1 - i
		var escort := at + Vector2(47 if slot < 2 else -47, 35 if slot % 2 == 0 else -35)
		_picture(PICTURES["lance"] as Texture2D, escort, Vector2(29, 18), alpha)


func _scan_caption(id: int, rect: Rect2) -> void:
	var data := _campaign.chart.stars[id]
	var tint := GOLD if id == _focus else RIM
	var right := rect.get_center().x > data.at.x
	var icon := rect.position + Vector2(68.0 if right else rect.size.x - 68.0, 76)
	var caption := rect.position + Vector2(150 if right else 4, 39)
	var brief := icon - data.at
	var ray := brief.normalized()
	var leader_start := data.at + ray * 46.0
	var leader_end := icon - ray * 67.0
	if brief.length() > 115.0:
		draw_line(leader_start, leader_end, Color(PLATE, .96), 7.0, true)
		draw_line(leader_start, leader_end, Color(tint, .75), 2.5, true)
	var scanned := id in _campaign.scanned
	if not scanned:
		var width := ThemeDB.fallback_font.get_string_size(data.title, HORIZONTAL_ALIGNMENT_LEFT, -1, 43).x
		var left := icon.x - 46.0 if right else icon.x + 46.0 - width
		_label(Vector2(left, icon.y + 12.0), data.title, 43, tint)
		if id in _campaign.visited:
			_label(Vector2(left, icon.y + 42.0), data.kind_name(), 25, QUIET)
		return
	_icon(icon, id)
	_label(caption, data.title, 43, tint)
	_label(caption + Vector2(0, 32), data.kind_name(), 25, QUIET)
	var font := ThemeDB.fallback_font
	var line := ""
	var row := 0
	for word in ("Nav · " + data.scan).split(" ", false):
		var next := word if line.is_empty() else line + " " + word
		if font.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x > 452.0:
			_label(caption + Vector2(0, 76 + 40 * row), line, 34, INK)
			row += 1
			line = word
		else:
			line = next
	_label(caption + Vector2(0, 76 + 40 * row), line, 34, INK)


func _icon(at: Vector2, id: int) -> void:
	var data := _campaign.chart.stars[id]
	match data.kind:
		StarChart.Kind.SPACE:
			draw_circle(at, 38.0, RIM, false, 2.8, true)
		StarChart.Kind.HOLE:
			draw_circle(at, 42.0, Color("#080913"), true, -1.0, true)
			for i in range(7, 0, -1):
				draw_arc(at, 40.0 + i * 3.0, 0.0, TAU, 50, Color(data.tint, .05), 3.5, true)
			draw_arc(at, 41.0, 0.0, TAU, 56, data.tint, 4.0, true)
			draw_line(at + Vector2(-58, 19), at + Vector2(58, -19), data.tint, 3.8, true)
		StarChart.Kind.BELT:
			_picture(PICTURES["gravel"] as Texture2D, at, Vector2(126, 124), 1.0)
		StarChart.Kind.GARDEN:
			var image: Texture2D = PICTURES["garden-drilled"] if id in _campaign.completed else PICTURES["garden"]
			_picture(image, at, Vector2(143, 132), 1.0)
		StarChart.Kind.PAIR:
			_point_light(at + Vector2(-20, 8), data.tint, 1.0, 1.95)
			_point_light(at + Vector2(22, -11), Color("#e0e9ff"), 1.0, 1.3)
		_:
			_point_light(at, data.tint, 1.0, 1.44 if id == StarChart.DIM else 2.14)


func _picture(texture: Texture2D, centre: Vector2, limits: Vector2, alpha: float) -> void:
	var size := texture.get_size()
	size *= minf(limits.x / size.x, limits.y / size.y)
	draw_texture_rect(texture, Rect2(centre - size * .5, size), false, Color(1, 1, 1, alpha))


func _centre_label(at: Vector2, words: String, font_size: int, tint: Color) -> void:
	var width := ThemeDB.fallback_font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	_label(at - Vector2(width * .5, 0), words, font_size, tint)


func _label(at: Vector2, words: String, font_size: int, tint: Color) -> void:
	var font := ThemeDB.fallback_font
	draw_string_outline(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 9, Color(PLATE, tint.a))
	draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, tint)
