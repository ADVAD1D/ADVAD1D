extends Sprite2D
## A cinematic illustration in the "feed" style: a two-colour picture (black + the logo's
## celeste) drawn on a grid of 4x6 glyph cells, from the kit in tools/ascii_feed/. It draws
## through Shaders/ascii_feed.gdshader (neon halo; only pixels brighter than its lit_threshold
## count as ink). The picture can be a window: frame_rect gives its frame, which opens first as
## a growing outline, and content_rect its content cells; the rest of the picture (frame, title
## bar) is chrome and shows as soon as it's open. Then the content prints cell by cell like a
## terminal, revealed is emitted, and it stays alive: twinkling stars, a SYNC counter that
## climbs to 100 (counter_finished) and short glitches that slide a row of content cells
## sideways (glitch_changed). It can also show a sprite as a small 3D model spinning in ASCII
## (ascii_model.gd) in model_rect. With autostart off it stays hidden until play(), for a
## window that pops up later (the ship window).
##
## Its text isn't in the picture: feed_text.gd children draw it with the game's font over the
## window (titles, labels, the SYNC line) and ascii_feed_log.gd the terminal and its fake log;
## they ask this node whether the window is open and which rows have printed, and follow its
## glitches. Other children can draw into the picture (stamp(), write_text(), restore(); first
## on preparing, so their art prints with the content) and ripple it (set_ripple()).
##
## Cells are (column, row) from the top left of the picture; a slot at -1 is off. The model and
## the twinkles are stamped into a copy of the picture with the glyphs of glyph_sheet
## (tools/ascii_feed/glifos.ase: ASCII 32-126 in its first 6 rows, 16 per row, and the blocks of
## row 8), so they get the same halo and print.

signal revealed
## The SYNC counter reached 100.
signal counter_finished
## A glitch slid a row of cells by shift picture pixels; row -1 when it's over.
signal glitch_changed(row: int, shift: float)
## In _ready, once the picture is loaded and before it's scanned (stars, rows with ink) and
## printed: children stamp their own art into it here.
signal preparing

const AsciiModel = preload("res://Scripts/Cinematics/ascii_model.gd")
const CELL := Vector2i(4, 6)
const FIRST_CHAR: int = 32
const LAST_CHAR: int = 126
const SHEET_COLUMNS: int = 16
## A star glyph and what it turns into while it twinkles.
const TWINKLE := {".": "+", "+": "*", "*": "+"}
## Glyphs past ASCII that write_text() and a model ramp can use: their cell in the sheet (row 6
## the box lines, row 7 the diagonals, row 8 the blocks).
const EXTRA_GLYPHS := {
	"░": Vector2i(0, 8), "▒": Vector2i(1, 8), "▓": Vector2i(2, 8), "█": Vector2i(3, 8),
	"▀": Vector2i(4, 8), "▄": Vector2i(5, 8), "■": Vector2i(8, 8),
	"─": Vector2i(0, 6), "│": Vector2i(1, 6), "┼": Vector2i(10, 6), "╳": Vector2i(15, 6),
	"╱": Vector2i(4, 7), "╲": Vector2i(5, 7),
}
## The glyphs of the model and the twinkles (Assets/Sprites/Feed/ascii_glyphs.png).
@export var glyph_sheet: Texture2D

@export_group("Window")
## Opens and prints on its own; off, it stays hidden until play() is called.
@export var autostart: bool = true
## The content cells (what prints and lives); zero size = the whole picture.
@export var content_rect: Rect2i = Rect2i()
## The window's frame in picture pixels, for the opening outline; zero size = no opening.
@export var frame_rect: Rect2i = Rect2i()
## Seconds the opening outline takes to grow to the frame.
@export var open_duration: float = 0.3
@export var open_steps: int = 5

@export_group("Print")
## Seconds before the window opens (the scene transition's static is still clearing), counted
## from play().
@export var reveal_delay: float = 0.35
## Seconds the print takes from the first content cell to the last.
@export var reveal_duration: float = 1.4
## Cell of the cursor that blinks once the picture is printed.
@export var cursor_cell: Vector2i = Vector2i(-1, -1)
@export var cursor_blink: float = 0.5

@export_group("SYNC")
## Seconds the SYNC counter (get_sync, 0 to 100) takes to reach 100 once the picture is
## printed; 0 = no counter.
@export var counter_duration: float = 20.0
## Off: the counter waits at 0 for start_counter() instead of starting with the print.
@export var counter_autostart: bool = true

@export_group("Twinkle")
## Every so many seconds a star ('.', '+' or '*' with empty cells all around) twinkles.
@export var twinkle_interval: float = 0.3
@export var twinkle_time: float = 0.4

@export_group("Glitch")
## Random wait between glitches (min, max seconds).
@export var glitch_interval: Vector2 = Vector2(2.5, 6.0)
@export var glitch_time: float = 0.08
## Most cells a glitch slides a row by.
@export var glitch_max_shift: int = 2

@export_group("Model")
## A sprite shown as a small 3D model spinning in ASCII in model_rect (it prints with the
## content, then turns). Empty = no model.
@export var model_texture: Texture2D
## The cells the model is drawn in.
@export var model_rect: Rect2i = Rect2i()
## Seconds per turn.
@export var model_turn_time: float = 4.0
## Frames per second of the turn (stepped, like the sea).
@export var model_frame_rate: float = 12.0
## Degrees the camera looks down on the model from (0 = side on, 90 = from above).
@export_range(0.0, 90.0) var model_elevation: float = 50.0
## The model's glyphs, from dark to bright.
@export var model_ramp: String = ".:-+=x%@#"

var _material: ShaderMaterial
var _image: Image
## The picture as it is in its file, for restore().
var _original: Image
var _sheet: Image
var _texture: ImageTexture
var _cells: Vector2i
## content_rect, or the whole picture when it has no size.
var _content: Rect2i
var _lit_threshold: float = 0.5
var _revealed: bool = false
var _dirty: bool = false
var _time: float = 0.0
var _counter_value: int = -1
## Star cell -> its own glyph.
var _stars: Dictionary = {}
## Star cell -> seconds left of its twinkle.
var _twinkling: Dictionary = {}
var _twinkle_timer: float = 0.0
var _rows_with_ink: Array[int] = []
var _glitch_timer: float = 0.0
var _glitch_left: float = 0.0
var _started: bool = false
var _open_value: float = 0.0
var _reveal_value: float = 0.0
var _counter_done: bool = false
## _time when the counter started; below 0 = not yet.
var _counter_start: float = -1.0
var _model: AsciiModel
## Frame index -> its rows of glyphs, rendered once.
var _model_frames: Dictionary = {}
var _model_lines: PackedStringArray = PackedStringArray()
var _model_index: int = -1
var _model_time: float = 0.0


func _ready() -> void:
	_material = material as ShaderMaterial
	if texture == null or glyph_sheet == null or _material == null:
		push_warning("ascii_feed.gd needs a texture, a glyph_sheet and the ascii_feed material: "
				+ str(get_path()))
		_revealed = true
		revealed.emit.call_deferred()
		return
	var threshold: Variant = _material.get_shader_parameter("lit_threshold")
	if threshold != null:
		_lit_threshold = threshold
	_image = texture.get_image()
	_image.convert(Image.FORMAT_RGBA8)
	_sheet = glyph_sheet.get_image()
	_sheet.convert(Image.FORMAT_RGBA8)
	_cells = Vector2i(floori(_image.get_width() / float(CELL.x)),
			floori(_image.get_height() / float(CELL.y)))
	_content = content_rect if content_rect.has_area() else Rect2i(Vector2i.ZERO, _cells)
	_original = _image.duplicate()
	if counter_autostart:
		_counter_start = 0.0
	preparing.emit()
	_scan_picture()
	_counter_value = 0
	if model_texture != null and model_rect.has_area():
		_model = AsciiModel.new(model_texture.get_image(), model_rect.size, CELL, model_elevation,
				model_ramp)
		_show_model_frame(0)
		add_glitch_rows(model_rect.position.y, model_rect.size.y)
	_texture = ImageTexture.create_from_image(_image)
	texture = _texture
	_dirty = false
	_material.set_shader_parameter("reveal_head", 0.0)
	_material.set_shader_parameter("content_rect", Vector4(_content.position.x, _content.position.y,
			_content.size.x, _content.size.y))
	_material.set_shader_parameter("frame_rect", Vector4(frame_rect.position.x,
			frame_rect.position.y, frame_rect.size.x, frame_rect.size.y))
	_material.set_shader_parameter("open_steps", float(maxi(open_steps, 1)))
	_material.set_shader_parameter("open_amount", 0.0 if _opens() else 1.0)
	_material.set_shader_parameter("cursor_cell", Vector2(cursor_cell))
	_material.set_shader_parameter("cursor_on", false)
	_material.set_shader_parameter("glitch_row", -1.0)
	_glitch_timer = randf_range(glitch_interval.x, glitch_interval.y)
	if autostart:
		play()
	else:
		visible = false


## Opens the window and prints it (on its own with autostart). Only the first call counts.
func play() -> void:
	if _started or _image == null:
		return
	_started = true
	visible = true
	var print_tween: Tween = create_tween()
	print_tween.tween_interval(reveal_delay)
	if _opens():
		print_tween.tween_method(_set_open_amount, 0.0, 1.0, open_duration)
	print_tween.tween_method(_set_reveal_head, 0.0, float(_content.get_area()), reveal_duration)
	print_tween.tween_callback(_on_revealed)


func _process(delta: float) -> void:
	if not _revealed or _image == null:
		return
	_time += delta
	_material.set_shader_parameter("cursor_on",
			cursor_cell.x >= 0 and fmod(_time, cursor_blink * 2.0) < cursor_blink)
	if counter_duration > 0.0 and _counter_start >= 0.0:
		_set_counter(roundi(100.0 * ease(clampf((_time - _counter_start) / counter_duration,
				0.0, 1.0), 0.5)))
	if _model != null:
		_model_time += delta
		_show_model_frame(floori(_model_time * model_frame_rate))
	_update_twinkle(delta)
	_update_glitch(delta)
	if _dirty:
		_texture.update(_image)
		_dirty = false


## Whether the window has opened (its chrome shows).
func is_open() -> bool:
	return _started and (not _opens() or _open_value >= 1.0)


## Whether the print has gone past that row of cells (rows above the content print when the
## window opens, rows below it at the end).
func is_row_printed(row: int) -> bool:
	if not is_open():
		return false
	if row < _content.position.y:
		return true
	if row >= _content.end.y:
		return _revealed
	return _reveal_value >= (row - _content.position.y + 1) * _content.size.x


## Rows of cells the glitches may slide too (for text drawn over them).
func add_glitch_rows(first: int, count: int) -> void:
	for row in range(first, first + count):
		if not _rows_with_ink.has(row):
			_rows_with_ink.append(row)


## The SYNC counter's value (0 to 100).
func get_sync() -> int:
	return maxi(_counter_value, 0)


## Starts the SYNC counter (with counter_autostart off); only the first call counts.
func start_counter() -> void:
	if _counter_start < 0.0:
		_counter_start = _time


## Copies cells of another glyph picture (same cell size) into this one.
func stamp(source: Image, source_cells: Rect2i, target_cell: Vector2i) -> void:
	if _image == null or not source_cells.has_area():
		return
	_image.blit_rect(source, Rect2i(source_cells.position * CELL, source_cells.size * CELL),
			target_cell * CELL)
	_dirty = true


## Writes text into the picture from target_cell on, a glyph per cell (ASCII and the
## EXTRA_GLYPHS).
func write_text(target_cell: Vector2i, text: String) -> void:
	if _image != null:
		_write(target_cell, text)


## Puts those cells back as they are in the picture's file.
func restore(cells: Rect2i) -> void:
	stamp(_original, cells, cells.position)


## Whether that cell has ink in the picture's file.
func has_ink(cell: Vector2i) -> bool:
	return _original != null and _cell_mask(_original, cell * CELL) != 0


## The stars in those cells stop twinkling (for cells something else draws into).
func forget_stars(cells: Rect2i) -> void:
	for cell in _stars.keys():
		if cells.has_point(cell):
			_stars.erase(cell)
			_twinkling.erase(cell)


## Rings of content cells in inverse video (ascii_feed.gdshader): radius picture pixels from
## centre (picture pixels from the top left); a negative radius hides them.
func set_ripple(centre: Vector2, radius: float) -> void:
	if _material == null:
		return
	_material.set_shader_parameter("ripple_center", centre)
	_material.set_shader_parameter("ripple_radius", radius)


## The next glitch comes now.
func glitch_now() -> void:
	if _glitch_left <= 0.0:
		_glitch_timer = 0.0


func _opens() -> bool:
	return frame_rect.has_area() and open_duration > 0.0


## Below 1 the shader draws the growing outline; at 1 (the tween's last step) the window.
func _set_open_amount(value: float) -> void:
	_open_value = value
	_material.set_shader_parameter("open_amount", value)


func _set_reveal_head(value: float) -> void:
	_reveal_value = value
	_material.set_shader_parameter("reveal_head", value)


func _on_revealed() -> void:
	_revealed = true
	revealed.emit()


## Finds the stars (isolated '.', '+', '*') and the rows that have ink, for the glitches; both
## only among the content cells, so the window's chrome never twinkles nor slides.
func _scan_picture() -> void:
	var masks: PackedInt32Array = PackedInt32Array()
	masks.resize(_cells.x * _cells.y)
	for row in _cells.y:
		for col in _cells.x:
			masks[row * _cells.x + col] = _cell_mask(_image, Vector2i(col, row) * CELL)
	var star_masks: Dictionary = {}
	for glyph in TWINKLE:
		star_masks[_cell_mask(_sheet, _glyph_origin(glyph))] = glyph
	for row in range(_content.position.y, _content.end.y):
		var has_ink: bool = false
		for col in range(_content.position.x, _content.end.x):
			var mask: int = masks[row * _cells.x + col]
			if mask == 0:
				continue
			has_ink = true
			if star_masks.has(mask) and _is_isolated(masks, col, row):
				_stars[Vector2i(col, row)] = star_masks[mask]
		if has_ink:
			_rows_with_ink.append(row)


func _is_isolated(masks: PackedInt32Array, col: int, row: int) -> bool:
	for y in range(row - 1, row + 2):
		for x in range(col - 1, col + 2):
			if (x == col and y == row) or x < 0 or y < 0 or x >= _cells.x or y >= _cells.y:
				continue
			if masks[y * _cells.x + x] != 0:
				return false
	return true


## The cell's ink as bits (one per pixel, row by row).
func _cell_mask(image: Image, origin: Vector2i) -> int:
	var mask: int = 0
	for y in CELL.y:
		for x in CELL.x:
			var colour: Color = image.get_pixel(origin.x + x, origin.y + y)
			if colour.get_luminance() * colour.a > _lit_threshold:
				mask |= 1 << (y * CELL.x + x)
	return mask


func _glyph_origin(character: String) -> Vector2i:
	if EXTRA_GLYPHS.has(character):
		return EXTRA_GLYPHS[character] * CELL
	var code: int = character.unicode_at(0) if not character.is_empty() else FIRST_CHAR
	if code < FIRST_CHAR or code > LAST_CHAR:
		code = "?".unicode_at(0)
	var index: int = code - FIRST_CHAR
	return Vector2i(index % SHEET_COLUMNS, floori(index / float(SHEET_COLUMNS))) * CELL


func _write(cell: Vector2i, text: String) -> void:
	for i in text.length():
		var target: Vector2i = cell + Vector2i(i, 0)
		if target.x < 0 or target.y < 0 or target.x >= _cells.x or target.y >= _cells.y:
			continue
		_image.blit_rect(_sheet, Rect2i(_glyph_origin(text[i]), CELL), target * CELL)
	_dirty = true


func _set_counter(value: int) -> void:
	if value == _counter_value:
		return
	_counter_value = value
	if value >= 100 and not _counter_done:
		_counter_done = true
		counter_finished.emit()


## Draws the model's frame for that step of the turn, only the cells that changed.
func _show_model_frame(step: int) -> void:
	var frames: int = maxi(roundi(model_turn_time * model_frame_rate), 1)
	var index: int = posmod(step, frames)
	if index == _model_index:
		return
	_model_index = index
	if not _model_frames.has(index):
		_model_frames[index] = _model.render(TAU * index / frames)
	var lines: PackedStringArray = _model_frames[index]
	for row in lines.size():
		var line: String = lines[row]
		var old: String = _model_lines[row] if row < _model_lines.size() else ""
		for column in line.length():
			if column < old.length() and old[column] == line[column]:
				continue
			_write(model_rect.position + Vector2i(column, row), line[column])
	_model_lines = lines


func _update_twinkle(delta: float) -> void:
	for cell in _twinkling.keys():
		_twinkling[cell] -= delta
		if _twinkling[cell] <= 0.0:
			_twinkling.erase(cell)
			_write(cell, _stars[cell])
	if _stars.is_empty():
		return
	_twinkle_timer -= delta
	if _twinkle_timer > 0.0:
		return
	_twinkle_timer = twinkle_interval
	var cell: Vector2i = _stars.keys().pick_random()
	if not _twinkling.has(cell):
		_twinkling[cell] = twinkle_time
		_write(cell, TWINKLE[_stars[cell]])


func _update_glitch(delta: float) -> void:
	if _glitch_left > 0.0:
		_glitch_left -= delta
		if _glitch_left <= 0.0:
			_material.set_shader_parameter("glitch_row", -1.0)
			glitch_changed.emit(-1, 0.0)
		return
	if _rows_with_ink.is_empty() or glitch_max_shift <= 0:
		return
	_glitch_timer -= delta
	if _glitch_timer > 0.0:
		return
	_glitch_timer = randf_range(glitch_interval.x, glitch_interval.y)
	_glitch_left = glitch_time
	var shift: int = randi_range(1, glitch_max_shift) * (1 if randf() < 0.5 else -1)
	var row: int = _rows_with_ink.pick_random()
	_material.set_shader_parameter("glitch_row", float(row))
	_material.set_shader_parameter("glitch_shift", float(shift))
	glitch_changed.emit(row, float(shift * CELL.x))
