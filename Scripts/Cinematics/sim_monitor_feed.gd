extends Node
## The simulation monitor of monitor_cinematic.tscn, a child of its feed picture (a Sprite2D with
## ascii_feed.gd): it brings the room to life by writing glyphs into the picture, and breaks it
## when the simulation crashes.
##
## - The server racks' lights blink at random, the console's top row of lights counts in binary
##   and the monitor's power light stays on.
## - The heartbeat display scrolls a trace of the subject's pulse (faster and irregular with
##   set_unrest(), random noise in the crash).
## - The session report on the monitor's screen (report, a feed_text.gd node): the arenas are
##   checked one by one once the picture has printed, then the result shows and the upload
##   (the feed's counter) starts; it ends as upload_done.
## - crash(): glyph garbage spreads over the picture from the screen, the lights go wild, the
##   picture's rows glitch nonstop and the report's text breaks.
##
## Cells are (column, row) of the picture (tools/ascii_feed/monitor_feed.ase).

const AsciiFeed = preload("res://Scripts/Cinematics/ascii_feed.gd")

## Glyphs the crash writes.
const GARBAGE: String = "#$%&@!?/\\|<>=+*01░▒▓█▀▄╳┼╱╲"
## Characters the crash puts in the report's text.
const TEXT_GARBAGE: String = "#$%&@!?/\\|<>=+*01"

@export_group("Lights")
@export var rack_leds: Array[Vector2i] = []
## How long a rack light keeps its state, at random between the two.
@export var rack_blink: Vector2 = Vector2(0.25, 1.6)
## The lights that count in binary, lowest bit first.
@export var counter_leds: Array[Vector2i] = []
@export var counter_step: float = 0.18
@export var power_led: Vector2i = Vector2i(-1, -1)
@export var led_on: String = "■"
@export var led_off: String = "."

@export_group("Heartbeat")
## The trace's cells: two rows, the lower one is the baseline.
@export var ecg_rect: Rect2i = Rect2i()
## Seconds per column of the trace.
@export var ecg_step: float = 0.06
## Columns from one beat to the next (calm, and with set_unrest()).
@export var ecg_period: int = 15
@export var ecg_period_unrest: Vector2i = Vector2i(5, 9)

@export_group("Report")
@export var report: Node2D
## The report's lines, in the order of report's label_positions: the subject, one per arena,
## the result and the upload ({bar} and {sync} are the feed's counter).
@export var subject_text: String = "SUBJECT: {name}"
@export var arena_texts: PackedStringArray = PackedStringArray(["01", "02", "03"])
@export var arena_pending: String = "%s --"
@export var arena_checked: String = "%s OK"
@export var result_text: String = "SIMULATION COMPLETE"
@export var upload_text: String = "UPLOAD {bar} {sync}%"
@export var upload_done: String = "UPLOAD OK"
## Seconds after the print before the first check, and between checks.
@export var check_delay: float = 0.6
@export var check_interval: float = 0.45
## A blip per check.
@export var check_sound: AudioStream
@export var check_volume_db: float = -14.0

@export_group("Crash")
## The cell the garbage spreads from (the middle of the monitor's screen).
@export var crash_origin: Vector2i = Vector2i(44, 11)
## Cells per second the garbage's front moves out (in columns; rows count 1.5x, as cells are
## taller than wide).
@export var crash_spread: float = 70.0
## Garbage glyphs written per second inside the front.
@export var crash_rate: float = 900.0
@export var crash_glitch_interval: Vector2 = Vector2(0.01, 0.05)
@export var crash_glitch_shift: int = 6

## The beat's shape, column by column: the top row's glyph, then the baseline's.
const BEAT: Array = [
	["", "╱"], ["╱", ""], ["╲", ""], ["", "╲"], ["", "_"], ["", "-"],
]

var _feed: AsciiFeed
var _rack_timers: Array[float] = []
var _counter_value: int = 0
var _counter_time: float = 0.0
var _trace: Array[PackedStringArray] = []
var _ecg_time: float = 0.0
var _beat_column: int = -1
var _until_beat: int = 0
var _unrest: bool = false
var _texts: PackedStringArray = PackedStringArray()
var _crashing: bool = false
var _crash_time: float = 0.0
var _crash_budget: float = 0.0
var _blip: AudioStreamPlayer


func _ready() -> void:
	_feed = get_parent() as AsciiFeed
	if _feed == null:
		push_warning("sim_monitor_feed.gd goes under the feed's Sprite2D: " + str(get_path()))
		return
	_feed.preparing.connect(_on_preparing)
	_feed.revealed.connect(_on_revealed)
	_feed.counter_finished.connect(_on_upload_finished)
	if check_sound != null:
		_blip = AudioStreamPlayer.new()
		_blip.stream = check_sound
		_blip.volume_db = check_volume_db
		_blip.bus = &"SFX"
		add_child(_blip)
	_texts = PackedStringArray([subject_text])
	for arena in arena_texts:
		_texts.append(arena_pending % arena)
	_texts.append_array(PackedStringArray(["", ""]))
	_show_texts()


## Faster, irregular heartbeat (the garbled lines before the crash).
func set_unrest(on: bool) -> void:
	_unrest = on
	_until_beat = mini(_until_beat, ecg_period_unrest.y)


## The simulation crashes: garbage, wild lights and glitches until the scene ends.
func crash() -> void:
	if _crashing or _feed == null:
		return
	_crashing = true
	_feed.glitch_interval = crash_glitch_interval
	_feed.glitch_max_shift = crash_glitch_shift
	_feed.glitch_now()


func _on_preparing() -> void:
	# The animated cells start in their first state, so they print with the rest
	for cell in rack_leds:
		_feed.write_text(cell, led_on if randf() < 0.5 else led_off)
		_rack_timers.append(randf_range(rack_blink.x, rack_blink.y))
	_show_counter()
	if power_led.x >= 0:
		_feed.write_text(power_led, led_on)
	for column in ecg_rect.size.x:
		_trace.append(PackedStringArray(["", "─"]))
	_until_beat = ecg_period >> 1
	_draw_trace()


func _on_revealed() -> void:
	# The picture's scan took the lone dots of the lights for stars: they'd twinkle over them
	for cell in rack_leds + counter_leds + [power_led]:
		_feed.forget_stars(Rect2i(cell, Vector2i.ONE))
	_feed.forget_stars(ecg_rect)
	await get_tree().create_timer(check_delay).timeout
	for i in arena_texts.size():
		if _crashing or not is_inside_tree():
			return
		_texts[1 + i] = arena_checked % arena_texts[i]
		_show_texts()
		if _blip != null:
			_blip.pitch_scale = 1.0 + i * 0.12
			_blip.play()
		await get_tree().create_timer(check_interval).timeout
	if _crashing or not is_inside_tree():
		return
	_texts[_texts.size() - 2] = result_text
	_texts[_texts.size() - 1] = upload_text
	_show_texts()
	_feed.start_counter()


func _on_upload_finished() -> void:
	if _crashing:
		return
	_texts[_texts.size() - 1] = upload_done
	_show_texts()


func _process(delta: float) -> void:
	if _feed == null or not _feed.is_open():
		return
	_update_racks(delta)
	_counter_time += delta
	if _counter_time >= counter_step:
		_counter_time = 0.0
		_counter_value += 1
		_show_counter()
	_ecg_time += delta
	while _ecg_time >= ecg_step:
		_ecg_time -= ecg_step
		_step_trace()
	if _crashing:
		_update_crash(delta)


func _update_racks(delta: float) -> void:
	for i in rack_leds.size():
		_rack_timers[i] -= delta * (8.0 if _crashing else 1.0)
		if _rack_timers[i] > 0.0:
			continue
		_rack_timers[i] = randf_range(rack_blink.x, rack_blink.y)
		_feed.write_text(rack_leds[i], led_on if randf() < 0.6 else led_off)


func _show_counter() -> void:
	for i in counter_leds.size():
		var on: bool = ((_counter_value >> i) & 1) == 1
		if _crashing:
			on = randf() < 0.5
		_feed.write_text(counter_leds[i], led_on if on else led_off)


## The trace moves a column left; the new column is the next one of the beat, or baseline.
func _step_trace() -> void:
	if _trace.is_empty():
		return
	_trace.pop_front()
	var column: PackedStringArray = PackedStringArray(["", "─"])
	if _crashing:
		column = PackedStringArray([GARBAGE[randi() % GARBAGE.length()] if randf() < 0.5 else "",
				"─" if randf() < 0.3 else GARBAGE[randi() % GARBAGE.length()]])
	elif _beat_column >= 0:
		column = PackedStringArray(BEAT[_beat_column])
		_beat_column += 1
		if _beat_column >= BEAT.size():
			_beat_column = -1
	else:
		_until_beat -= 1
		if _until_beat <= 0:
			_beat_column = 0
			_until_beat = randi_range(ecg_period_unrest.x, ecg_period_unrest.y) if _unrest \
					else ecg_period
	_trace.append(column)
	_draw_trace()


func _draw_trace() -> void:
	for column in _trace.size():
		for row in 2:
			var glyph: String = _trace[column][row]
			_feed.write_text(ecg_rect.position + Vector2i(column, row),
					glyph if not glyph.is_empty() else " ")


func _update_crash(delta: float) -> void:
	_crash_time += delta
	var radius: float = _crash_time * crash_spread
	_crash_budget += crash_rate * delta * clampf(_crash_time * 2.0, 0.2, 1.0)
	var size: Vector2i = Vector2i(_feed.texture.get_size()) / AsciiFeed.CELL
	while _crash_budget >= 1.0:
		_crash_budget -= 1.0
		var angle: float = randf() * TAU
		var distance: float = sqrt(randf()) * radius
		var cell: Vector2i = crash_origin + Vector2i(roundi(cos(angle) * distance),
				roundi(sin(angle) * distance / 1.5))
		if cell.x < 0 or cell.y < 0 or cell.x >= size.x or cell.y >= size.y:
			continue
		var glyph: String = " " if randf() < 0.25 else GARBAGE[randi() % GARBAGE.length()]
		_feed.write_text(cell, glyph)
	if power_led.x >= 0:
		_feed.write_text(power_led, led_on if randf() < 0.5 else " ")
	var broken: PackedStringArray = PackedStringArray()
	for text in _texts:
		broken.append(_break_text(text))
	_set_report(broken)


## The text with some of its characters swapped for garbage (more as the crash goes on).
func _break_text(text: String) -> String:
	var chance: float = clampf(_crash_time * 0.8, 0.15, 0.9)
	var out: String = ""
	for character in text.replace("{bar}", "##########").replace("{sync}", "100"):
		out += TEXT_GARBAGE[randi() % TEXT_GARBAGE.length()] if randf() < chance \
				and character != " " else character
	return out


func _show_texts() -> void:
	_set_report(_texts)


func _set_report(texts: PackedStringArray) -> void:
	if report != null:
		report.set("label_texts", texts)
