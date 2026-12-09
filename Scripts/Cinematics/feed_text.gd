extends Node2D
## The text of a feed window (the parent, a Sprite2D with ascii_feed.gd), drawn with the game's
## font (Kenney Pixel) instead of the picture's glyphs: the title in the window's title bar,
## shown when the window opens, and labels in its content, each shown once the print has reached
## its row. In celeste with a soft halo (two faint outlines that add up where letters are close,
## like the picture's halo), and slid sideways by the window's glitches when they hit its row.
##
## It undoes the picture's scale (pixel_scale game pixels per picture pixel), so the font draws
## 1:1 and stays crisp: its coordinates are game pixels from the picture's top left, and
## positions are text baselines.
##
## Labels can hold {name} (the pilot, in capitals), {sync} (the SYNC counter, 3 digits) and one
## {bar} (the counter as a bar of segments). ascii_feed_log.gd extends this with the terminal.

const AsciiFeed = preload("res://Scripts/Cinematics/ascii_feed.gd")

@export var font: Font = preload("res://Assets/Fonts/Kenney Pixel.ttf")
@export var font_size: int = 16
## Height of the capitals at font_size, to centre text on a row.
@export var cap_height: float = 7.0
## Game pixels per picture pixel (the feed sprite's scale on screen).
@export var pixel_scale: float = 1.5
@export var text_color: Color = Color(0.169, 1.0, 1.0)
## The halo: an outline close to the letters and a wide faint one (their alpha is the strength).
@export var glow_color: Color = Color(0.169, 1.0, 1.0, 0.2)
@export var glow_size: int = 2
@export var glow_wide_color: Color = Color(0.169, 1.0, 1.0, 0.07)
@export var glow_wide_size: int = 6

@export_group("Title")
## Drawn centred on the frame, in the title bar.
@export var title: String = ""
## Vertical centre of the title bar, in picture pixels (the kit's bars go from y 6 to 14).
@export var title_center_y: float = 10.0

@export_group("Labels")
@export var label_texts: PackedStringArray = PackedStringArray()
## Baseline of each label's first letter, or of its middle with label_centered.
@export var label_positions: PackedVector2Array = PackedVector2Array()
@export var label_centered: bool = false
@export var name_fallback: String = "UNKNOWN"
## Most letters of {name}.
@export var name_length: int = 13
## The {bar}: how many segments, their size and the gap between them (game pixels).
@export var bar_segments: int = 10
@export var bar_segment_size: Vector2 = Vector2(4, 7)
@export var bar_gap: float = 1.0
## Space after the bar, before the text that follows it.
@export var bar_margin: float = 3.0
## Alpha of the segments not filled yet.
@export var bar_empty_alpha: float = 0.2

var _feed: AsciiFeed
## The glitching band (top and bottom, game pixels) and how far it slides.
var _glitch_band: Vector2 = Vector2(-1.0, -1.0)
var _glitch_shift: float = 0.0


func _ready() -> void:
	_feed = get_parent() as AsciiFeed
	if _feed == null:
		push_warning(get_script().resource_path.get_file()
				+ " goes under a Sprite2D with ascii_feed.gd: " + str(get_path()))
		return
	scale = Vector2.ONE / pixel_scale
	if _feed.centered and _feed.texture != null:
		position = -_feed.texture.get_size() * 0.5
	_feed.glitch_changed.connect(_on_glitch_changed)
	for label_position in label_positions:
		_feed.add_glitch_rows(_row_of(label_position.y), 1)


func _process(_delta: float) -> void:
	if _feed != null and _feed.is_open():
		queue_redraw()


func _draw() -> void:
	if _feed == null or not _feed.is_open():
		return
	if not title.is_empty():
		var frame: Rect2 = Rect2(_feed.frame_rect)
		var centre_x: float = (frame.position.x + frame.size.x * 0.5) * pixel_scale
		var width: float = _text_width(title)
		_draw_text(Vector2(roundf(centre_x - width * 0.5),
				roundf(title_center_y * pixel_scale + cap_height * 0.5)), title)
	for i in mini(label_texts.size(), label_positions.size()):
		var at: Vector2 = label_positions[i]
		if not _feed.is_row_printed(_row_of(at.y)):
			continue
		_draw_label(label_texts[i], at)


## The pilot's name for the feeds: capitals, name_fallback if there's none.
func pilot_name() -> String:
	var pilot: String = GameManager.player_name.strip_edges().to_upper()
	return pilot if not pilot.is_empty() else name_fallback


## Draws text with its halo at a baseline, slid if a glitch is on its row.
func _draw_text(baseline: Vector2, text: String, color: Color = text_color) -> void:
	if text.is_empty():
		return
	baseline.x += _glitch_offset(baseline.y)
	if glow_wide_size > 0:
		draw_string_outline(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
				glow_wide_size, glow_wide_color)
	if glow_size > 0:
		draw_string_outline(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
				glow_size, glow_color)
	draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _text_width(text: String) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


func _draw_label(template: String, at: Vector2) -> void:
	var text: String = template.replace("{name}", pilot_name().left(name_length))
	text = text.replace("{sync}", "%03d" % _feed.get_sync())
	var parts: PackedStringArray = text.split("{bar}", true, 1)
	var has_bar: bool = parts.size() > 1
	var bar_width: float = bar_segments * bar_segment_size.x + (bar_segments - 1) * bar_gap
	var x: float = at.x
	if label_centered:
		var width: float = _text_width(parts[0]) + (bar_width + bar_margin
				+ _text_width(parts[1]) if has_bar else 0.0)
		x = roundf(at.x - width * 0.5)
	_draw_text(Vector2(x, at.y), parts[0])
	if not has_bar:
		return
	x += _text_width(parts[0])
	_draw_bar(Vector2(x + _glitch_offset(at.y), at.y))
	_draw_text(Vector2(x + bar_width + bar_margin, at.y), parts[1])


## The SYNC counter as segments sitting on the baseline, with the text's halo.
func _draw_bar(baseline: Vector2) -> void:
	var filled: int = roundi(_feed.get_sync() / 100.0 * bar_segments)
	for i in bar_segments:
		var rect: Rect2 = Rect2(baseline + Vector2(i * (bar_segment_size.x + bar_gap),
				-bar_segment_size.y), bar_segment_size)
		if i < filled:
			draw_rect(rect.grow(glow_wide_size * 0.5), glow_wide_color)
			draw_rect(rect.grow(glow_size * 0.5), glow_color)
			draw_rect(rect, text_color)
		else:
			draw_rect(rect, Color(text_color, bar_empty_alpha))


## The cell row a text at that baseline is on (for the print and the glitches).
func _row_of(baseline_y: float) -> int:
	return floori((baseline_y - cap_height * 0.5) / pixel_scale / AsciiFeed.CELL.y)


func _glitch_offset(baseline_y: float) -> float:
	if _glitch_band.x < 0.0:
		return 0.0
	var middle: float = baseline_y - cap_height * 0.5
	return _glitch_shift if middle >= _glitch_band.x and middle < _glitch_band.y else 0.0


func _on_glitch_changed(row: int, shift: float) -> void:
	if row < 0:
		_glitch_band = Vector2(-1.0, -1.0)
		return
	var cell_height: float = AsciiFeed.CELL.y * pixel_scale
	_glitch_band = Vector2(row * cell_height, (row + 1) * cell_height)
	_glitch_shift = shift * pixel_scale
