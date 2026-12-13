extends Node2D
## Procedural ASCII art backdrop for mental_control.tscn, drawn behind the captain sprite
## and above Background/Waves using the feed glyph sheet (ascii_glyphs.png).
##
## Renders three animated ASCII domains across the 520x300 stage:
## 1. Left upper panel: multi-layer neural network harvesting pilot inputs into robot memory.
## 2. Right upper panel: heavy ASCII laser weapons charging, recoiling, and firing beams.
## 3. Lower panorama (left + right + crossfire): robot war army bombarding planetary defenses.

const CELL := Vector2i(4, 6)
const FIRST_CHAR: int = 32
const LAST_CHAR: int = 126
const SHEET_COLS: int = 16
const EXTRA_GLYPHS := {
	"░": Vector2i(0, 8),
	"▒": Vector2i(1, 8),
	"▓": Vector2i(2, 8),
	"█": Vector2i(3, 8),
	"▀": Vector2i(4, 8),
	"▄": Vector2i(5, 8),
	"▌": Vector2i(6, 8),
	"▐": Vector2i(7, 8),
	"■": Vector2i(8, 8),
	"─": Vector2i(0, 6),
	"│": Vector2i(1, 6),
	"┌": Vector2i(2, 6),
	"┐": Vector2i(3, 6),
	"└": Vector2i(4, 6),
	"┘": Vector2i(5, 6),
	"├": Vector2i(6, 6),
	"┤": Vector2i(7, 6),
	"┬": Vector2i(8, 6),
	"┴": Vector2i(9, 6),
	"┼": Vector2i(10, 6),
	"╳": Vector2i(15, 6),
	"╱": Vector2i(4, 7),
	"╲": Vector2i(5, 7),
}
const STAGE_TAGS: PackedStringArray = [
	"CH09:INTERCEPT",
	"MIND_LOCK:ON",
	"NEURAL_INJECT",
	"WAR_PROTOCOL",
	"KILL_SWITCH!",
]
const INPUT_LABELS: PackedStringArray = ["MOV", "AIM", "DSH", "ATK"]
const EXPLOSION_FRAMES := [
	["  *  ", " *+* ", "  *  "],
	["╲ │ ╱", "─ ╳ ─", "╱ │ ╲"],
	["░▒▓▒░", "▒▓█▓▒", "░▒▓▒░"],
	[" .:. ", ".: :.", " . . "],
]

@export var glyph_sheet: Texture2D = preload("res://Assets/Sprites/Feed/ascii_glyphs.png")
@export var cyan_color: Color = Color(0.169, 1.0, 1.0, 1.0)
@export var hot_cyan_color: Color = Color(0.82, 1.0, 1.0, 1.0)
@export var alert_color: Color = Color(1.0, 0.24, 0.35, 1.0)
@export var amber_color: Color = Color(1.0, 0.74, 0.3, 1.0)
@export var reveal_duration: float = 1.1

var _atlas: ImageTexture
var _time: float = 0.0
var _reveal: float = 0.0
var _stage: int = 0
var _glitch_y: float = -100.0
var _glitch_shift: float = 0.0
var _glitch_timer: float = 1.2
var _glitch_left: float = 0.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_build_atlas()


func set_stage(new_stage: int) -> void:
	_stage = clampi(new_stage, 0, 4)
	trigger_glitch()


func trigger_glitch() -> void:
	_glitch_left = 0.11
	_glitch_y = float(randi_range(1, 34) * CELL.y)
	_glitch_shift = float(randi_range(-3, 3) * CELL.x)
	if is_zero_approx(_glitch_shift):
		_glitch_shift = float(CELL.x * 2)


func _process(delta: float) -> void:
	_time += delta
	if reveal_duration > 0.0:
		_reveal = minf(1.0, _reveal + delta / reveal_duration)
	else:
		_reveal = 1.0
	_update_glitch(delta)
	queue_redraw()


func _update_glitch(delta: float) -> void:
	if _glitch_left > 0.0:
		_glitch_left -= delta
		if _glitch_left <= 0.0:
			_glitch_y = -100.0
			_glitch_shift = 0.0
		return
	_glitch_timer -= delta * (1.0 + float(_stage) * 0.45)
	if _glitch_timer <= 0.0:
		_glitch_timer = randf_range(0.8, 2.2)
		trigger_glitch()


func _build_atlas() -> void:
	if glyph_sheet == null:
		return
	var src: Image = glyph_sheet.get_image()
	src.convert(Image.FORMAT_RGBA8)
	var out: Image = Image.create(src.get_width(), src.get_height(), false, Image.FORMAT_RGBA8)
	for y in src.get_height():
		for x in src.get_width():
			var px: Color = src.get_pixel(x, y)
			if px.get_luminance() * px.a > 0.4:
				out.set_pixel(x, y, Color(1.0, 1.0, 1.0, 1.0))
			else:
				out.set_pixel(x, y, Color(1.0, 1.0, 1.0, 0.0))
	_atlas = ImageTexture.create_from_image(out)


func _draw() -> void:
	if _atlas == null:
		return
	_draw_top_banner()
	if _reveal > 0.12:
		_draw_neural_network_panel()
	if _reveal > 0.28:
		_draw_laser_weapons_panel()
	if _reveal > 0.45:
		_draw_war_battlefield()
	_draw_hologram_pedestal()


func _draw_top_banner() -> void:
	var bar_rect := Rect2(8, 5, 504, 14)
	draw_rect(bar_rect, Color(0.0, 0.03, 0.05, 0.72))
	draw_rect(bar_rect, Color(cyan_color, 0.35), false, 1.0)
	_draw_ascii(Vector2(12, 9), "[!] EXT_LINK // SIM_BREACH", hot_cyan_color)

	var wave_chars: String = "_.-~^~-."
	var phase: int = floori(_time * 14.0)
	var osc: String = ""
	for i in 26:
		osc += wave_chars[(i + phase) % wave_chars.length()]
	var wave_col: Color = alert_color if _stage >= 3 else cyan_color
	_draw_ascii(Vector2(204, 9), "│" + osc + "│", Color(wave_col, 0.9))

	var tag: String = "[" + STAGE_TAGS[_stage] + "]"
	var tag_col: Color = alert_color if _stage >= 2 else hot_cyan_color
	if _stage == 4 and fmod(_time, 0.3) < 0.15:
		tag_col = amber_color
	var tag_x: float = 508.0 - float(tag.length() * CELL.x)
	_draw_ascii(Vector2(tag_x, 9), tag, tag_col)


func _draw_neural_network_panel() -> void:
	var boost: float = 1.0 if _stage == 2 or _stage >= 3 else 0.78
	var panel := Rect2(8, 23, 168, 102)
	var border_col: Color = alert_color if _stage == 2 else cyan_color
	_draw_panel(panel, "NEURAL_NET // AI_CORE", Color(border_col, 0.85 * boost))

	var speed: float = 5.5 if _stage >= 2 else 3.2
	var step: int = floori(_time * speed)
	var active_in: int = posmod(step, 4)
	var active_hid: int = posmod(step + 1, 4)
	var active_out: int = posmod(floori(float(step) * 0.5), 3)

	var in_y: Array[float] = [39.0, 55.0, 71.0, 87.0]
	var hid_y: Array[float] = [39.0, 55.0, 71.0, 87.0]
	var out_y: Array[float] = [46.0, 64.0, 82.0]

	# Draw ASCII synaptic web between Input -> Hidden -> Bot Memory layers.
	for i in 4:
		var y0: float = in_y[i]
		var is_hot: bool = (i == active_in)
		var syn_col: Color = alert_color if (is_hot and _stage >= 2) else Color(cyan_color, 0.42)
		if is_hot and _stage < 2:
			syn_col = hot_cyan_color
		_draw_ascii(Vector2(42, y0), "───┼───", syn_col, 1.0, is_hot)
		if i < 3:
			_draw_ascii(Vector2(52, y0 + 7.0), "╲ ╱", Color(cyan_color, 0.3), 1.0, false)

	for h in 4:
		var yh: float = hid_y[h]
		var hot_h: bool = (h == active_hid)
		var h_col: Color = alert_color if (hot_h and _stage >= 2) else Color(cyan_color, 0.45)
		if hot_h and _stage < 2:
			h_col = hot_cyan_color
		_draw_ascii(Vector2(86, yh), "───┼──>", h_col, 1.0, hot_h)

	# Traveling activation pulse glyph across synapses.
	var pulse_lane: float = fmod(_time * speed, 2.0)
	var pulse_pos: Vector2
	if pulse_lane < 1.0:
		pulse_pos = Vector2(lerpf(42.0, 70.0, pulse_lane), in_y[active_in])
	else:
		pulse_pos = Vector2(lerpf(86.0, 114.0, pulse_lane - 1.0),
				lerpf(hid_y[active_hid], out_y[active_out], pulse_lane - 1.0))
	var pulse_col: Color = alert_color if _stage >= 2 else hot_cyan_color
	_draw_ascii(pulse_pos.round(), "*", pulse_col)

	# Input layer neurons (pilot combat controls).
	for i in 4:
		var hot: bool = (i == active_in)
		var lbl_col: Color = hot_cyan_color if hot else Color(cyan_color, 0.72)
		var node_txt: String = "(@)" if hot else "(o)"
		var node_col: Color = alert_color if (hot and _stage >= 2) else lbl_col
		_draw_ascii(Vector2(14, in_y[i]), INPUT_LABELS[i], lbl_col, 1.0, false)
		_draw_ascii(Vector2(28, in_y[i]), node_txt, node_col, 1.0, hot)

	# Hidden layer neurons.
	for h in 4:
		var hot: bool = (h == active_hid)
		var glyph: String = "[█]" if hot else "[#]"
		var col: Color = amber_color if (hot and _stage >= 2) else Color(cyan_color, 0.85)
		if hot and _stage < 2:
			col = hot_cyan_color
		_draw_ascii(Vector2(72, hid_y[h]), glyph, col, 1.0, hot)

	# Output layer (subjugated robot soldier memory banks).
	for o in 3:
		var hot: bool = (o == active_out)
		var out_txt: String = "<█>BOT" if hot else "<M>BOT"
		var out_col: Color = alert_color if hot else Color(cyan_color, 0.82)
		_draw_ascii(Vector2(116, out_y[o]), out_txt, out_col, 1.0, hot)

	# Mind-extraction tether streaming from the central subject into the neural net.
	var bits: String = "01101001"
	var shift: int = posmod(floori(_time * 10.0), bits.length())
	var stream: String = "<~" + bits.substr(shift, 4) + "~"
	var tether_col: Color = alert_color if _stage >= 1 else Color(cyan_color, 0.65)
	_draw_ascii(Vector2(176, 62), stream, tether_col)
	_draw_ascii(Vector2(176, 76), "<~MIND~", Color(tether_col, 0.75))

	# Live training epoch / weight telemetry row.
	var epoch: int = 400 + posmod(floori(_time * 19.0), 599)
	var weight: float = 0.84 + 0.15 * absf(sin(_time * 2.3))
	var footer: String = "EP:%03d W:%.2f MEM>>BOTS" % [epoch, weight]
	_draw_ascii(Vector2(14, 113), footer, Color(hot_cyan_color, 0.88), 1.0, false)


func _draw_laser_weapons_panel() -> void:
	var panel := Rect2(344, 23, 168, 102)
	var border_col: Color = alert_color if _stage >= 2 else cyan_color
	_draw_panel(panel, "LASER_ARMS // MK-IV", Color(border_col, 0.85))

	var rate: float = 2.4 if _stage >= 2 else 1.5
	var cycle_a: float = fmod(_time * rate, 1.0)
	var firing_a: bool = cycle_a > 0.52 and cycle_a < 0.86
	var recoil_a: float = -4.0 if (cycle_a > 0.52 and cycle_a < 0.64) else 0.0

	# Upper ASCII Heavy Pulse Laser Cannon.
	var gx_a: float = 350.0 + recoil_a
	var gun_col: Color = hot_cyan_color if firing_a else cyan_color
	_draw_ascii(Vector2(gx_a, 37), " .─[██]─._", gun_col)
	_draw_ascii(Vector2(gx_a, 44), "[▓│┼┼│====>", gun_col)
	_draw_ascii(Vector2(gx_a, 51), " /╱▀▀╲\\", Color(cyan_color, 0.75), 1.0, false)
	_draw_ascii(Vector2(494, 40), "[▒▓]", Color(cyan_color, 0.7), 1.0, false)
	_draw_ascii(Vector2(494, 47), "[▓█]", alert_color if firing_a else Color(cyan_color, 0.7))

	if firing_a:
		var beam_a: String = "================┼=====>" if fmod(_time * 24.0, 2.0) < 1.0 \
				else "────────────────┼─────>"
		_draw_ascii(Vector2(gx_a + 44.0, 44), beam_a, alert_color)
		_draw_ascii(Vector2(486, 38), "╲│╱", amber_color)
		_draw_ascii(Vector2(486, 44), "─╳─", hot_cyan_color)
		_draw_ascii(Vector2(486, 50), "╱│╲", amber_color)
	else:
		var dots: String = ". . . . ." if cycle_a > 0.25 else "  . . .  "
		_draw_ascii(Vector2(gx_a + 48.0, 44), dots, Color(cyan_color, 0.45), 1.0, false)

	# Lower ASCII Twin-Barrel Bot Laser Turret (staggered phase).
	var cycle_b: float = fmod(_time * rate + 0.5, 1.0)
	var firing_b: bool = cycle_b > 0.52 and cycle_b < 0.86
	var recoil_b: float = -4.0 if (cycle_b > 0.52 and cycle_b < 0.64) else 0.0
	var gx_b: float = 350.0 + recoil_b
	var core_b: String = "[██]" if firing_b else ("[▓▓]" if cycle_b > 0.28 else "[░░]")
	var col_b: Color = hot_cyan_color if firing_b else cyan_color

	_draw_ascii(Vector2(gx_b, 71), "  ╱▀[▓▓]▀▀>", col_b)
	_draw_ascii(Vector2(gx_b, 78), "─┤█" + core_b + "===>", col_b)
	_draw_ascii(Vector2(gx_b, 85), "  ╲▄[▓▓]▄▄>", col_b)
	_draw_ascii(Vector2(494, 75), "<██▌", alert_color if firing_b else Color(cyan_color, 0.7))
	_draw_ascii(Vector2(494, 82), "<▓▓▌", Color(cyan_color, 0.7), 1.0, false)

	if firing_b:
		_draw_ascii(Vector2(gx_b + 44.0, 71), "──────────────────────*", hot_cyan_color)
		_draw_ascii(Vector2(gx_b + 44.0, 78), "======================╳", alert_color)
		_draw_ascii(Vector2(gx_b + 44.0, 85), "──────────────────────*", hot_cyan_color)
		_draw_ascii(Vector2(488, 78), "▓█", amber_color)

	# Capacitor charge bar at bottom of weapon panel.
	var charge_pct: int = clampi(roundi(maxf(cycle_a, cycle_b) * 100.0), 0, 99)
	var filled: int = clampi(roundi(charge_pct / 12.5), 0, 8)
	var bar: String = "█".repeat(filled) + "░".repeat(8 - filled)
	var status: String = "FIRE!" if (firing_a or firing_b) else "CHRG "
	var status_col: Color = alert_color if (firing_a or firing_b) else hot_cyan_color
	_draw_ascii(Vector2(350, 113), "PWR:[" + bar + "] " + status, status_col, 1.0, false)


func _draw_war_battlefield() -> void:
	var war_hot: bool = _stage >= 3
	var border_col: Color = alert_color if war_hot else cyan_color
	var left_rect := Rect2(8, 130, 168, 92)
	var right_rect := Rect2(344, 130, 168, 92)
	_draw_panel(left_rect, "WAR_FRONT // BOT_ARMY", Color(border_col, 0.85))
	_draw_panel(right_rect, "PLANET_DEF // ASSAULT", Color(border_col, 0.85))

	var march_step: int = posmod(floori(_time * (5.0 if war_hot else 3.2)), 2)

	# Airborne drone bombers flying over both sectors + orbital laser drops.
	for d in 2:
		var dx_l: float = 16.0 + fmod(_time * 26.0 + float(d) * 68.0, 124.0)
		var dy_l: float = 144.0 + float(d) * 10.0
		_draw_ascii(Vector2(roundf(dx_l), dy_l), "<-V->", hot_cyan_color)
		if fmod(_time * 3.0 + float(d) * 0.7, 1.4) < 0.45:
			_draw_ascii(Vector2(roundf(dx_l + 8.0), dy_l + 7.0), "│", alert_color)
			_draw_ascii(Vector2(roundf(dx_l + 8.0), dy_l + 14.0), "*", amber_color)

		var dx_r: float = 478.0 - fmod(_time * 28.0 + float(d) * 66.0, 122.0)
		var dy_r: float = 144.0 + float(d) * 9.0
		_draw_ascii(Vector2(roundf(dx_r), dy_r), "/=V=\\", alert_color if war_hot else hot_cyan_color)
		if fmod(_time * 3.6 + float(d) * 0.5, 1.2) < 0.5:
			_draw_ascii(Vector2(roundf(dx_r + 8.0), dy_r + 7.0), "│", alert_color)
			_draw_ascii(Vector2(roundf(dx_r + 8.0), dy_r + 14.0), "┼", alert_color)

	# Left Sector: Marching Subjugated Robot Soldiers firing laser volleys rightwards.
	for u in 3:
		var ux: float = 14.0 + float(u) * 48.0 + float(march_step * 2)
		var uy: float = 175.0
		var legs: String = " / \\ " if ((u + march_step) % 2 == 0) else " │ │ "
		var bot_col: Color = hot_cyan_color if (u == 2 and war_hot) else cyan_color
		_draw_ascii(Vector2(ux, uy), " [o] ", bot_col)
		_draw_ascii(Vector2(ux, uy + 7.0), "/│█│=>", bot_col)
		_draw_ascii(Vector2(ux, uy + 14.0), legs, Color(bot_col, 0.8), 1.0, false)

		var shot_t: float = fmod(_time * (2.6 if war_hot else 1.7) + float(u) * 0.37, 1.0)
		if shot_t < 0.65:
			var bx: float = ux + 26.0 + shot_t * 32.0
			if bx < 162.0:
				_draw_ascii(Vector2(roundf(bx), uy + 7.0), "==>", alert_color)

	# Cross-stage laser tracers streaking behind the Captain from Left army to Right planet!
	var volley_count: int = 4 if war_hot else 2
	for v in volley_count:
		var vt: float = fmod(_time * (1.35 if war_hot else 0.9) + float(v) * 0.27, 1.0)
		var vx: float = lerpf(164.0, 344.0, vt)
		var vy: float = 156.0 + float(v % 3) * 16.0
		_draw_ascii(Vector2(roundf(vx), vy), "====>", alert_color)

	# Right Sector: Planetary Defense Skyline / Towers under heavy bombardment.
	var skyline_col: Color = Color(cyan_color, 0.82)
	_draw_ascii(Vector2(354, 174), "  /^\\  ", skyline_col, 1.0, false)
	_draw_ascii(Vector2(354, 181), " [███] ", skyline_col)
	_draw_ascii(Vector2(354, 188), " │┼┼┼│ ", skyline_col, 1.0, false)

	_draw_ascii(Vector2(406, 168), " _[▓]_ ", skyline_col, 1.0, false)
	_draw_ascii(Vector2(406, 175), " │███│ ", skyline_col)
	_draw_ascii(Vector2(406, 182), " │▒▓▒│ ", skyline_col, 1.0, false)
	_draw_ascii(Vector2(406, 189), "_│███│_", skyline_col, 1.0, false)

	_draw_ascii(Vector2(460, 176), " /▀█▀\\ ", skyline_col, 1.0, false)
	_draw_ascii(Vector2(460, 183), " [▓█▓] ", skyline_col)
	_draw_ascii(Vector2(460, 190), " │:::│ ", skyline_col, 1.0, false)

	# Counter-fire tracers from planetary defenses.
	var def_t: float = fmod(_time * 1.9, 1.0)
	var def_x: float = lerpf(400.0, 348.0, def_t)
	_draw_ascii(Vector2(roundf(def_x), 170.0), "<───", hot_cyan_color)

	# Multi-frame ASCII explosions blooming across the planetary defense zone & warfront.
	var exp_spots: Array[Vector2] = [
		Vector2(360, 168),
		Vector2(416, 164),
		Vector2(466, 170),
		Vector2(124, 162),
	]
	var active_exps: int = 4 if war_hot else 3
	for e in active_exps:
		var et: float = fmod(_time * (2.2 if war_hot else 1.4) + float(e) * 0.41, 1.4)
		if et < 0.96:
			var frame_idx: int = clampi(floori(et / 0.24), 0, EXPLOSION_FRAMES.size() - 1)
			var frame_rows: Array = EXPLOSION_FRAMES[frame_idx]
			var ecol: Color = alert_color if frame_idx < 2 else amber_color
			if frame_idx == 3:
				ecol = Color(cyan_color, 0.55)
			var origin: Vector2 = exp_spots[e]
			for r in frame_rows.size():
				_draw_ascii(origin + Vector2(0, float(r) * 7.0), frame_rows[r], ecol)

	# Ground horizon & war telemetry footers on both panels.
	var ground: String = "▀▀▓▓▀▀▀▀▒▀▀▀▓▓▓▀▀▀▀▒▀▀▓▓▀▀▀▀▒▀▀▀▓▓▀▀▀▀▒"
	_draw_ascii(Vector2(12, 198), ground, Color(cyan_color, 0.6), 1.0, false)
	_draw_ascii(Vector2(348, 198), ground, Color(cyan_color, 0.6), 1.0, false)

	var bots_deployed: int = 1024 + posmod(floori(_time * 47.0), 8900)
	_draw_ascii(Vector2(14, 210), "BOT_UNITS:%04d >> MARCH" % bots_deployed,
			alert_color if war_hot else Color(hot_cyan_color, 0.85), 1.0, false)

	var shield_pct: int = maxi(4, 78 - _stage * 18 - posmod(floori(_time * 3.0), 9))
	var planet_msg: String = "SHIELD:%02d%% [CRITICAL]" % shield_pct
	_draw_ascii(Vector2(350, 210), planet_msg,
			alert_color if shield_pct < 40 else amber_color, 1.0, false)


func _draw_hologram_pedestal() -> void:
	# Holographic emitter bar spanning the captain's shoulders right above the dialogue panel.
	var ped_rect := Rect2(180, 215, 160, 11)
	draw_rect(ped_rect, Color(0.0, 0.04, 0.06, 0.88))
	draw_rect(ped_rect, Color(cyan_color, 0.6), false, 1.0)
	_draw_ascii(Vector2(186, 218), "├======[ HOLO_FEED ]======┤", hot_cyan_color)


func _draw_panel(rect: Rect2, title: String, border_col: Color) -> void:
	draw_rect(rect, Color(0.0, 0.025, 0.042, 0.68))
	draw_rect(rect, Color(border_col, 0.35), false, 1.0)
	var header: String = "┌─[ " + title + " ]─┐"
	_draw_ascii(rect.position + Vector2(4, 3), header, border_col)


func _draw_ascii(
	pos: Vector2,
	text: String,
	color: Color,
	glyph_scale: float = 1.0,
	glow: bool = true
) -> void:
	if text.is_empty() or _atlas == null:
		return
	var cell_w: float = float(CELL.x) * glyph_scale
	var cell_h: float = float(CELL.y) * glyph_scale
	var slide: float = 0.0
	if absf(pos.y - _glitch_y) <= cell_h:
		slide = _glitch_shift
	var base := Vector2(roundf(pos.x + slide), roundf(pos.y))
	var glow_col := Color(color.r, color.g, color.b, color.a * 0.24)
	for i in text.length():
		var ch: String = text[i]
		if ch == " ":
			continue
		var src := Rect2(Vector2(_glyph_origin(ch)), Vector2(CELL))
		var dst := Rect2(base + Vector2(float(i) * cell_w, 0.0), Vector2(cell_w, cell_h))
		if glow:
			draw_texture_rect_region(_atlas, dst.grow(1.0), src, glow_col)
		draw_texture_rect_region(_atlas, dst, src, color)


func _glyph_origin(ch: String) -> Vector2i:
	if EXTRA_GLYPHS.has(ch):
		return EXTRA_GLYPHS[ch] * CELL
	var code: int = ch.unicode_at(0)
	if code < FIRST_CHAR or code > LAST_CHAR:
		code = 63
	var idx: int = code - FIRST_CHAR
	return Vector2i(idx % SHEET_COLS, floori(float(idx) / float(SHEET_COLS))) * CELL
