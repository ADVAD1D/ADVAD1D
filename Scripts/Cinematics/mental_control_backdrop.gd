extends Node2D
## Procedural dark ASCII art backdrop for mental_control.tscn, drawn behind the captain
## sprite and above Background/Waves using the feed glyph sheet (ascii_glyphs.png).
##
## Uses deep shadows, low-key brooding cyan ink, and stark crimson highlights so the three
## ASCII domains (neural network, laser weapons, war) emerge ominously out of the dark as
## the revelation escalates.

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
@export var cyan_color: Color = Color(0.14, 0.74, 0.8, 1.0)
@export var hot_cyan_color: Color = Color(0.72, 0.96, 0.98, 1.0)
@export var alert_color: Color = Color(0.95, 0.14, 0.22, 1.0)
@export var amber_color: Color = Color(0.92, 0.46, 0.16, 1.0)
@export var reveal_duration: float = 1.6

var _atlas: ImageTexture
var _time: float = 0.0
var _reveal: float = 0.0
var _stage: int = 0
var _threat: float = 0.0
var _glitch_y: float = -100.0
var _glitch_shift: float = 0.0
var _glitch_timer: float = 1.1
var _glitch_left: float = 0.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_build_atlas()


func set_stage(new_stage: int) -> void:
	_stage = clampi(new_stage, 0, 4)
	trigger_glitch()


func trigger_glitch() -> void:
	_glitch_left = 0.14
	_glitch_y = float(randi_range(1, 34) * CELL.y)
	_glitch_shift = float(randi_range(-4, 4) * CELL.x)
	if is_zero_approx(_glitch_shift):
		_glitch_shift = float(CELL.x * 2)


func _process(delta: float) -> void:
	_time += delta
	if reveal_duration > 0.0:
		_reveal = minf(1.0, _reveal + delta / reveal_duration)
	else:
		_reveal = 1.0
	var target_threat: float = clampf(float(_stage) / 3.0, 0.0, 1.0)
	_threat = move_toward(_threat, target_threat, delta * 0.85)
	_update_glitch(delta)
	queue_redraw()


func _update_glitch(delta: float) -> void:
	if _glitch_left > 0.0:
		_glitch_left -= delta
		if _glitch_left <= 0.0:
			_glitch_y = -100.0
			_glitch_shift = 0.0
		return
	_glitch_timer -= delta * (1.0 + float(_stage) * 0.55)
	if _glitch_timer <= 0.0:
		_glitch_timer = randf_range(0.65, 1.9)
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
	_draw_dark_atmosphere()
	_draw_top_banner()
	if _reveal > 0.14:
		_draw_neural_network_panel()
	if _reveal > 0.3:
		_draw_laser_weapons_panel()
	if _reveal > 0.48:
		_draw_war_battlefield()
	_draw_hologram_pedestal()
	_draw_dramatic_shadows()


func _draw_dark_atmosphere() -> void:
	# Shadow veil over the background waves so they remain subtly visible behind the panels.
	draw_rect(Rect2(0, 0, 520, 300), Color(0.0, 0.008, 0.014, 0.18))
	# Dark shadow column directly behind the Captain silhouette for stark contrast.
	draw_rect(Rect2(174, 20, 172, 208), Color(0.0, 0.0, 0.0, 0.54))
	# Subtle ominous crimson pulse radiating from behind the Captain during high-tension stages.
	if _threat > 0.05:
		var pulse: float = 0.55 + 0.45 * sin(_time * (2.6 if _stage >= 3 else 1.5))
		var crimson_a: float = _threat * 0.14 * pulse
		draw_rect(Rect2(0, 0, 520, 232), Color(0.75, 0.03, 0.07, crimson_a))
		# Subtle dark-red edge bars tightening around the frame.
		var edge_a: float = _threat * 0.22 * pulse
		draw_rect(Rect2(0, 0, 520, 14), Color(0.45, 0.0, 0.03, edge_a))
		draw_rect(Rect2(0, 218, 520, 14), Color(0.45, 0.0, 0.03, edge_a))
		draw_rect(Rect2(0, 0, 12, 300), Color(0.45, 0.0, 0.03, edge_a))
		draw_rect(Rect2(508, 0, 12, 300), Color(0.45, 0.0, 0.03, edge_a))


func _draw_dramatic_shadows() -> void:
	# Subtle drifting interference band across the dark backdrop.
	var scan_y: float = fmod(_time * 26.0, 240.0)
	draw_rect(Rect2(0, scan_y, 520, 2), Color(0.0, 0.0, 0.0, 0.45))
	draw_rect(Rect2(0, scan_y + 2, 520, 1), Color(alert_color if _stage >= 3 else cyan_color, 0.09))
	# Deep shadow framing at the outer edges of the stage.
	draw_rect(Rect2(0, 0, 520, 5), Color(0.0, 0.0, 0.0, 0.78))
	draw_rect(Rect2(0, 224, 520, 76), Color(0.0, 0.0, 0.0, 0.55))


func _panel_vis(spotlight: bool) -> float:
	if _stage == 4:
		return 0.55 if fmod(_time, 0.28) < 0.14 else 0.85
	if spotlight:
		return 1.0
	return 0.68 if _stage == 0 else 0.82


func _draw_top_banner() -> void:
	var bar_rect := Rect2(8, 5, 504, 14)
	draw_rect(bar_rect, Color(0.0, 0.012, 0.02, 0.88))
	var frame_col: Color = alert_color if _stage >= 3 else cyan_color
	draw_rect(bar_rect, Color(frame_col, 0.26), false, 1.0)
	_draw_ascii(Vector2(12, 9), "[!] EXT_LINK // SIM_BREACH", Color(hot_cyan_color, 0.88))

	var wave_chars: String = "_.-~^~-."
	var phase: int = floori(_time * (16.0 if _stage >= 3 else 11.0))
	var osc: String = ""
	for i in 26:
		osc += wave_chars[(i + phase) % wave_chars.length()]
	var wave_col: Color = alert_color if _stage >= 3 else Color(cyan_color, 0.75)
	_draw_ascii(Vector2(204, 9), "│" + osc + "│", wave_col)

	var tag: String = "[" + STAGE_TAGS[_stage] + "]"
	var tag_col: Color = alert_color if _stage >= 1 else Color(hot_cyan_color, 0.85)
	if _stage == 4 and fmod(_time, 0.26) < 0.13:
		tag_col = amber_color
	var tag_x: float = 508.0 - float(tag.length() * CELL.x)
	_draw_ascii(Vector2(tag_x, 9), tag, tag_col)


func _draw_neural_network_panel() -> void:
	var spotlight: bool = (_stage == 1 or _stage == 2)
	var vis: float = _panel_vis(spotlight)
	var panel := Rect2(8, 23, 168, 102)
	var border_col: Color = alert_color if _stage >= 2 else cyan_color
	_draw_panel(panel, "NEURAL_NET // AI_CORE", Color(border_col, 0.75 * vis))

	var speed: float = 5.8 if _stage >= 2 else 2.8
	var step: int = floori(_time * speed)
	var active_in: int = posmod(step, 4)
	var active_hid: int = posmod(step + 1, 4)
	var active_out: int = posmod(floori(float(step) * 0.5), 3)

	var in_y: Array[float] = [39.0, 55.0, 71.0, 87.0]
	var hid_y: Array[float] = [39.0, 55.0, 71.0, 87.0]
	var out_y: Array[float] = [46.0, 64.0, 82.0]

	# Draw shadowy ASCII synaptic web between Input -> Hidden -> Bot Memory layers.
	for i in 4:
		var y0: float = in_y[i]
		var is_hot: bool = (i == active_in)
		var syn_col: Color = alert_color if (is_hot and _stage >= 1) else Color(cyan_color, 0.34 * vis)
		if is_hot and _stage == 0:
			syn_col = Color(hot_cyan_color, 0.75 * vis)
		_draw_ascii(Vector2(42, y0), "───┼───", syn_col, 1.0, is_hot)
		if i < 3:
			_draw_ascii(Vector2(52, y0 + 7.0), "╲ ╱", Color(cyan_color, 0.22 * vis), 1.0, false)

	for h in 4:
		var yh: float = hid_y[h]
		var hot_h: bool = (h == active_hid)
		var h_col: Color = alert_color if (hot_h and _stage >= 1) else Color(cyan_color, 0.36 * vis)
		if hot_h and _stage == 0:
			h_col = Color(hot_cyan_color, 0.75 * vis)
		_draw_ascii(Vector2(86, yh), "───┼──>", h_col, 1.0, hot_h)

	# Traveling activation pulse glyph across synapses.
	var pulse_lane: float = fmod(_time * speed, 2.0)
	var pulse_pos: Vector2
	if pulse_lane < 1.0:
		pulse_pos = Vector2(lerpf(42.0, 70.0, pulse_lane), in_y[active_in])
	else:
		pulse_pos = Vector2(lerpf(86.0, 114.0, pulse_lane - 1.0),
				lerpf(hid_y[active_hid], out_y[active_out], pulse_lane - 1.0))
	var pulse_col: Color = alert_color if _stage >= 1 else Color(hot_cyan_color, 0.85)
	_draw_ascii(pulse_pos.round(), "*", pulse_col)

	# Input layer neurons (pilot combat controls).
	for i in 4:
		var hot: bool = (i == active_in)
		var lbl_col: Color = Color(hot_cyan_color, 0.88 * vis) if hot else Color(cyan_color, 0.58 * vis)
		var node_txt: String = "(@)" if hot else "(o)"
		var node_col: Color = Color(alert_color, vis) if (hot and _stage >= 1) else lbl_col
		_draw_ascii(Vector2(14, in_y[i]), INPUT_LABELS[i], lbl_col, 1.0, false)
		_draw_ascii(Vector2(28, in_y[i]), node_txt, node_col, 1.0, hot)

	# Hidden layer neurons.
	for h in 4:
		var hot: bool = (h == active_hid)
		var glyph: String = "[█]" if hot else "[#]"
		var col: Color = Color(amber_color, vis) if (hot and _stage >= 2) else Color(cyan_color, 0.68 * vis)
		if hot and _stage < 2:
			col = Color(hot_cyan_color, 0.82 * vis)
		_draw_ascii(Vector2(72, hid_y[h]), glyph, col, 1.0, hot)

	# Output layer (subjugated robot soldier memory banks).
	for o in 3:
		var hot: bool = (o == active_out)
		var out_txt: String = "<█>BOT" if hot else "<M>BOT"
		var out_col: Color = Color(alert_color, vis) if hot else Color(cyan_color, 0.64 * vis)
		_draw_ascii(Vector2(116, out_y[o]), out_txt, out_col, 1.0, hot)

	# Mind-extraction tether streaming from the central subject into the neural net.
	var bits: String = "01101001"
	var shift: int = posmod(floori(_time * 10.0), bits.length())
	var stream: String = "<~" + bits.substr(shift, 4) + "~"
	var tether_col: Color = Color(alert_color, 0.92) if _stage >= 1 else Color(cyan_color, 0.45)
	_draw_ascii(Vector2(176, 62), stream, tether_col)
	_draw_ascii(Vector2(176, 76), "<~MIND~", Color(tether_col, 0.82))

	# Live training epoch / weight telemetry row.
	var epoch: int = 400 + posmod(floori(_time * 19.0), 599)
	var weight: float = 0.84 + 0.15 * absf(sin(_time * 2.3))
	var footer: String = "EP:%03d W:%.2f MEM>>BOTS" % [epoch, weight]
	_draw_ascii(Vector2(14, 113), footer, Color(hot_cyan_color, 0.72 * vis), 1.0, false)


func _draw_laser_weapons_panel() -> void:
	var spotlight: bool = (_stage == 2 or _stage == 3)
	var vis: float = _panel_vis(spotlight)
	var panel := Rect2(344, 23, 168, 102)
	var border_col: Color = alert_color if _stage >= 2 else cyan_color
	_draw_panel(panel, "LASER_ARMS // MK-IV", Color(border_col, 0.75 * vis))

	var rate: float = 2.5 if _stage >= 2 else 1.35
	var cycle_a: float = fmod(_time * rate, 1.0)
	var firing_a: bool = cycle_a > 0.54 and cycle_a < 0.86
	var recoil_a: float = -4.0 if (cycle_a > 0.54 and cycle_a < 0.65) else 0.0

	# Upper ASCII Heavy Pulse Laser Cannon.
	var gx_a: float = 350.0 + recoil_a
	var gun_col: Color = Color(hot_cyan_color, 0.92 * vis) if firing_a else Color(cyan_color, 0.72 * vis)
	_draw_ascii(Vector2(gx_a, 37), " .─[██]─._", gun_col)
	_draw_ascii(Vector2(gx_a, 44), "[▓│┼┼│====>", gun_col)
	_draw_ascii(Vector2(gx_a, 51), " /╱▀▀╲\\", Color(cyan_color, 0.55 * vis), 1.0, false)
	_draw_ascii(Vector2(494, 40), "[▒▓]", Color(cyan_color, 0.52 * vis), 1.0, false)
	_draw_ascii(Vector2(494, 47), "[▓█]",
			Color(alert_color, vis) if firing_a else Color(cyan_color, 0.52 * vis))

	if firing_a:
		var beam_a: String = "================┼=====>" if fmod(_time * 24.0, 2.0) < 1.0 \
				else "────────────────┼─────>"
		_draw_ascii(Vector2(gx_a + 44.0, 44), beam_a, Color(alert_color, vis))
		_draw_ascii(Vector2(486, 38), "╲│╱", Color(amber_color, vis))
		_draw_ascii(Vector2(486, 44), "─╳─", Color(hot_cyan_color, vis))
		_draw_ascii(Vector2(486, 50), "╱│╲", Color(amber_color, vis))
	else:
		var dots: String = ". . . . ." if cycle_a > 0.25 else "  . . .  "
		_draw_ascii(Vector2(gx_a + 48.0, 44), dots, Color(cyan_color, 0.34 * vis), 1.0, false)

	# Lower ASCII Twin-Barrel Bot Laser Turret (staggered phase).
	var cycle_b: float = fmod(_time * rate + 0.5, 1.0)
	var firing_b: bool = cycle_b > 0.54 and cycle_b < 0.86
	var recoil_b: float = -4.0 if (cycle_b > 0.54 and cycle_b < 0.65) else 0.0
	var gx_b: float = 350.0 + recoil_b
	var core_b: String = "[██]" if firing_b else ("[▓▓]" if cycle_b > 0.28 else "[░░]")
	var col_b: Color = Color(hot_cyan_color, 0.92 * vis) if firing_b else Color(cyan_color, 0.72 * vis)

	_draw_ascii(Vector2(gx_b, 71), "  ╱▀[▓▓]▀▀>", col_b)
	_draw_ascii(Vector2(gx_b, 78), "─┤█" + core_b + "===>", col_b)
	_draw_ascii(Vector2(gx_b, 85), "  ╲▄[▓▓]▄▄>", col_b)
	_draw_ascii(Vector2(494, 75), "<██▌",
			Color(alert_color, vis) if firing_b else Color(cyan_color, 0.52 * vis))
	_draw_ascii(Vector2(494, 82), "<▓▓▌", Color(cyan_color, 0.52 * vis), 1.0, false)

	if firing_b:
		_draw_ascii(Vector2(gx_b + 44.0, 71), "──────────────────────*", Color(hot_cyan_color, 0.85 * vis))
		_draw_ascii(Vector2(gx_b + 44.0, 78), "======================╳", Color(alert_color, vis))
		_draw_ascii(Vector2(gx_b + 44.0, 85), "──────────────────────*", Color(hot_cyan_color, 0.85 * vis))
		_draw_ascii(Vector2(488, 78), "▓█", Color(amber_color, vis))

	# Capacitor charge bar at bottom of weapon panel.
	var charge_pct: int = clampi(roundi(maxf(cycle_a, cycle_b) * 100.0), 0, 99)
	var filled: int = clampi(roundi(charge_pct / 12.5), 0, 8)
	var bar: String = "█".repeat(filled) + "░".repeat(8 - filled)
	var status: String = "FIRE!" if (firing_a or firing_b) else "CHRG "
	var status_col: Color = Color(alert_color, vis) if (firing_a or firing_b) else Color(hot_cyan_color, 0.72 * vis)
	_draw_ascii(Vector2(350, 113), "PWR:[" + bar + "] " + status, status_col, 1.0, false)


func _draw_war_battlefield() -> void:
	var war_hot: bool = _stage >= 3
	var vis: float = _panel_vis(war_hot)
	var border_col: Color = alert_color if war_hot else cyan_color
	var left_rect := Rect2(8, 130, 168, 92)
	var right_rect := Rect2(344, 130, 168, 92)
	_draw_panel(left_rect, "WAR_FRONT // BOT_ARMY", Color(border_col, 0.78 * vis))
	_draw_panel(right_rect, "PLANET_DEF // ASSAULT", Color(border_col, 0.78 * vis))

	var march_step: int = posmod(floori(_time * (5.2 if war_hot else 3.0)), 2)

	# Airborne drone bombers flying over both sectors + orbital laser drops.
	for d in 2:
		var dx_l: float = 16.0 + fmod(_time * 26.0 + float(d) * 68.0, 124.0)
		var dy_l: float = 144.0 + float(d) * 10.0
		_draw_ascii(Vector2(roundf(dx_l), dy_l), "<-V->", Color(hot_cyan_color, 0.85 * vis))
		if fmod(_time * 3.0 + float(d) * 0.7, 1.4) < 0.45:
			_draw_ascii(Vector2(roundf(dx_l + 8.0), dy_l + 7.0), "│", Color(alert_color, vis))
			_draw_ascii(Vector2(roundf(dx_l + 8.0), dy_l + 14.0), "*", Color(amber_color, vis))

		var dx_r: float = 478.0 - fmod(_time * 28.0 + float(d) * 66.0, 122.0)
		var dy_r: float = 144.0 + float(d) * 9.0
		var drone_col: Color = Color(alert_color, vis) if war_hot else Color(hot_cyan_color, 0.8 * vis)
		_draw_ascii(Vector2(roundf(dx_r), dy_r), "/=V=\\", drone_col)
		if fmod(_time * 3.6 + float(d) * 0.5, 1.2) < 0.5:
			_draw_ascii(Vector2(roundf(dx_r + 8.0), dy_r + 7.0), "│", Color(alert_color, vis))
			_draw_ascii(Vector2(roundf(dx_r + 8.0), dy_r + 14.0), "┼", Color(alert_color, vis))

	# Left Sector: Marching Subjugated Robot Soldiers firing laser volleys rightwards.
	for u in 3:
		var ux: float = 14.0 + float(u) * 48.0 + float(march_step * 2)
		var uy: float = 175.0
		var legs: String = " / \\ " if ((u + march_step) % 2 == 0) else " │ │ "
		var bot_col: Color = Color(hot_cyan_color, vis) if (u == 2 and war_hot) else Color(cyan_color, 0.78 * vis)
		_draw_ascii(Vector2(ux, uy), " [o] ", bot_col)
		_draw_ascii(Vector2(ux, uy + 7.0), "/│█│=>", bot_col)
		_draw_ascii(Vector2(ux, uy + 14.0), legs, Color(bot_col, 0.68), 1.0, false)

		var shot_t: float = fmod(_time * (2.6 if war_hot else 1.7) + float(u) * 0.37, 1.0)
		if shot_t < 0.65:
			var bx: float = ux + 26.0 + shot_t * 32.0
			if bx < 162.0:
				_draw_ascii(Vector2(roundf(bx), uy + 7.0), "==>", Color(alert_color, vis))

	# Cross-stage laser tracers streaking behind the Captain from Left army to Right planet.
	var volley_count: int = 4 if war_hot else 2
	for v in volley_count:
		var vt: float = fmod(_time * (1.4 if war_hot else 0.85) + float(v) * 0.27, 1.0)
		var vx: float = lerpf(164.0, 344.0, vt)
		var vy: float = 156.0 + float(v % 3) * 16.0
		_draw_ascii(Vector2(roundf(vx), vy), "====>", Color(alert_color, vis))

	# Right Sector: Planetary Defense Skyline / Towers under heavy bombardment.
	var skyline_col: Color = Color(cyan_color, 0.66 * vis)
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
	_draw_ascii(Vector2(roundf(def_x), 170.0), "<───", Color(hot_cyan_color, 0.82 * vis))

	# Multi-frame ASCII explosions blooming across the planetary defense zone & warfront.
	var exp_spots: Array[Vector2] = [
		Vector2(360, 168),
		Vector2(416, 164),
		Vector2(466, 170),
		Vector2(124, 162),
	]
	var active_exps: int = 4 if war_hot else 3
	for e in active_exps:
		var et: float = fmod(_time * (2.3 if war_hot else 1.35) + float(e) * 0.41, 1.4)
		if et < 0.96:
			var frame_idx: int = clampi(floori(et / 0.24), 0, EXPLOSION_FRAMES.size() - 1)
			var frame_rows: Array = EXPLOSION_FRAMES[frame_idx]
			var ecol: Color = Color(alert_color, vis) if frame_idx < 2 else Color(amber_color, vis)
			if frame_idx == 3:
				ecol = Color(cyan_color, 0.42 * vis)
			var origin: Vector2 = exp_spots[e]
			for r in frame_rows.size():
				_draw_ascii(origin + Vector2(0, float(r) * 7.0), frame_rows[r], ecol)

	# Ground horizon & war telemetry footers on both panels.
	var ground: String = "▀▀▓▓▀▀▀▀▒▀▀▀▓▓▓▀▀▀▀▒▀▀▓▓▀▀▀▀▒▀▀▀▓▓▀▀▀▀▒"
	_draw_ascii(Vector2(12, 198), ground, Color(cyan_color, 0.45 * vis), 1.0, false)
	_draw_ascii(Vector2(348, 198), ground, Color(cyan_color, 0.45 * vis), 1.0, false)

	var bots_deployed: int = 1024 + posmod(floori(_time * 47.0), 8900)
	var units_col: Color = Color(alert_color, vis) if war_hot else Color(hot_cyan_color, 0.7 * vis)
	_draw_ascii(Vector2(14, 210), "BOT_UNITS:%04d >> MARCH" % bots_deployed,
			units_col, 1.0, false)

	var shield_pct: int = maxi(4, 78 - _stage * 18 - posmod(floori(_time * 3.0), 9))
	var planet_msg: String = "SHIELD:%02d%% [CRITICAL]" % shield_pct
	var shld_col: Color = Color(alert_color, vis) if shield_pct < 40 else Color(amber_color, 0.85 * vis)
	_draw_ascii(Vector2(350, 210), planet_msg, shld_col, 1.0, false)


func _draw_hologram_pedestal() -> void:
	var ped_rect := Rect2(180, 215, 160, 11)
	draw_rect(ped_rect, Color(0.0, 0.014, 0.022, 0.94))
	var ped_col: Color = alert_color if _stage >= 3 else cyan_color
	draw_rect(ped_rect, Color(ped_col, 0.42), false, 1.0)
	_draw_ascii(Vector2(186, 218), "├======[ HOLO_FEED ]======┤", Color(hot_cyan_color, 0.78))


func _draw_panel(rect: Rect2, title: String, border_col: Color) -> void:
	draw_rect(rect, Color(0.0, 0.01, 0.018, 0.76))
	draw_rect(rect, Color(border_col, 0.3), false, 1.0)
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
	var glow_col := Color(color.r, color.g, color.b, color.a * 0.22)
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
