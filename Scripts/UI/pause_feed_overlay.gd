extends Control
## The pause menu's "feed" frame, like the game's trailer: the paused arena seen as a
## recording on the simulation's monitor. Viewfinder brackets in the four corners, a header
## with the arena's name (it glitches now and then), a blinking "SIM [] PAUSED" light, the
## sim clock (T+, the time played since the scene loaded; it stops while paused) and a line
## under it, plus the cinematics' ASCII sea in a strip under that line (the Sea child, with
## feed_waves.gdshader and its transparent background), as in the trailer.
##
## Everything takes the arena's colour from the pause menu (pause_menu.gd calls setup() with
## its palette's outline colour). Not translated: a sim readout, like the THREAT labels.
## Process mode ALWAYS (the pause menu's): it animates while the game is paused.

const PREFIX: String = "ADVAD // "
## Characters a glitch puts in the arena's name.
const GLITCH_CHARS: String = "%<$#@&*!/=+?_"

@export var font: Font = preload("res://Assets/Fonts/Kenney Pixel.ttf")
@export var font_size: int = 16
## Height of the capitals at font_size (the REC light is as tall).
@export var cap_height: float = 7.0
## Distance of the brackets from the screen's edges, their arms and thickness (game px).
@export var margin: float = 10.0
@export var bracket_arm: float = 22.0
@export var bracket_width: float = 2.0
## The header's baseline below the top brackets' corner, and the line's distance under it.
@export var header_baseline: float = 15.0
@export var line_gap: float = 6.0
## Space between the header and the brackets' vertical arms.
@export var header_inset: float = 12.0
## The "recording" light before PAUSED: red like the trailer's, blinking.
@export var rec_color: Color = Color(0.9, 0.16, 0.2)
@export var rec_blink_time: float = 0.5
## Seconds between the name's glitches (random between x and y) and how long one lasts.
@export var glitch_interval: Vector2 = Vector2(1.5, 4.0)
@export var glitch_time: float = 0.14
## Halo of texts, lines and brackets: a close outline and a wide faint one (their alphas).
@export var glow_alpha: float = 0.22
@export var glow_wide_alpha: float = 0.08

var _color: Color = Color(0.0, 1.0, 1.0)
var _title: String = PREFIX + "ARENA 01"
var _shown_title: String = PREFIX + "ARENA 01"
## Game time played since the scene loaded, not counting pauses.
var _sim_time: float = 0.0
## Real time, for the blink and the glitches.
var _clock: float = 0.0
var _next_glitch: float = 0.0
var _glitch_left: float = 0.0

@onready var _sea: ColorRect = $Sea


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sea.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_next_glitch = randf_range(glitch_interval.x, glitch_interval.y)


## The arena's colour (texts, lines, brackets and the sea) and its name: "ARENA 0N", or
## "TRAINING SIM // ARENA 0N" in its tutorial. The sea is the same colour dimmed by its
## material's brightness (0.2: the menu's CRT multiplies the screen by 3.5, so a dimmer
## value would come out as bright as the texts).
func setup(color: Color, arena_number: int, training: bool) -> void:
	_color = color
	var arena_name: String = "ARENA %02d" % arena_number
	_title = PREFIX + ("TRAINING SIM // " + arena_name if training else arena_name)
	_shown_title = _title
	var sea_material: ShaderMaterial = _sea.material as ShaderMaterial
	if sea_material:
		sea_material.set_shader_parameter("wave_color", color)
	queue_redraw()


func _process(delta: float) -> void:
	if not get_tree().paused:
		_sim_time += delta
	if not is_visible_in_tree():
		return
	var real_delta: float = delta / maxf(Engine.time_scale, 0.001)
	_clock += real_delta
	if _glitch_left > 0.0:
		_glitch_left -= real_delta
		if _glitch_left <= 0.0:
			_shown_title = _title
	elif _clock >= _next_glitch:
		_shown_title = _garble(_title)
		_glitch_left = glitch_time
		_next_glitch = _clock + randf_range(glitch_interval.x, glitch_interval.y)
	queue_redraw()


func _draw() -> void:
	var frame: Rect2 = Rect2(Vector2(margin, margin), size - Vector2(margin, margin) * 2.0)
	_draw_brackets(frame)
	var baseline: float = frame.position.y + header_baseline
	var left: float = frame.position.x + header_inset
	var right: float = frame.end.x - header_inset
	_draw_text(Vector2(left, baseline), _shown_title)
	# Right side, from the right edge: the clock, then "SIM [] PAUSED"
	var clock: String = _clock_text()
	var x: float = right - _text_width(clock)
	_draw_text(Vector2(x, baseline), clock)
	x -= 24.0 + _text_width("PAUSED")
	_draw_text(Vector2(x, baseline), "PAUSED")
	x -= 5.0 + cap_height
	if fmod(_clock, rec_blink_time * 2.0) < rec_blink_time:
		_draw_glow_rect(Rect2(x, baseline - cap_height, cap_height, cap_height), rec_color)
	x -= 5.0 + _text_width("SIM")
	_draw_text(Vector2(x, baseline), "SIM")
	_draw_glow_rect(Rect2(left - 2.0, baseline + line_gap, right - left + 4.0, 1.0),
			Color(_color, 0.75))


## Four L-shaped viewfinder brackets on the corners of `frame`.
func _draw_brackets(frame: Rect2) -> void:
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		var point: Vector2 = frame.position + frame.size * corner
		var x: float = point.x if corner.x == 0.0 else point.x - bracket_arm
		var y: float = point.y if corner.y == 0.0 else point.y - bracket_width
		_draw_glow_rect(Rect2(x, y, bracket_arm, bracket_width), _color)
		x = point.x if corner.x == 0.0 else point.x - bracket_width
		y = point.y if corner.y == 0.0 else point.y - bracket_arm
		_draw_glow_rect(Rect2(x, y, bracket_width, bracket_arm), _color)


func _draw_glow_rect(rect: Rect2, color: Color) -> void:
	draw_rect(rect.grow(3.0), Color(color, color.a * glow_wide_alpha))
	draw_rect(rect.grow(1.0), Color(color, color.a * glow_alpha))
	draw_rect(rect, color)


func _draw_text(baseline: Vector2, text: String) -> void:
	draw_string_outline(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6,
			Color(_color, glow_wide_alpha))
	draw_string_outline(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 2,
			Color(_color, glow_alpha))
	draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, _color)


func _text_width(text: String) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


## T+MM:SS.cc, like the trailer.
func _clock_text() -> String:
	var minutes: int = mini(floori(_sim_time / 60.0), 99)
	var seconds: int = floori(fmod(_sim_time, 60.0))
	var hundredths: int = floori(fmod(_sim_time, 1.0) * 100.0)
	return "T+%02d:%02d.%02d" % [minutes, seconds, hundredths]


## The name with a few characters swapped for symbols (never the "ADVAD // " prefix).
func _garble(text: String) -> String:
	var result: String = text
	for _i in randi_range(2, 4):
		var at: int = randi_range(PREFIX.length(), result.length() - 1)
		var glyph: String = GLITCH_CHARS[randi() % GLITCH_CHARS.length()]
		result = result.substr(0, at) + glyph + result.substr(at + 1)
	return result
