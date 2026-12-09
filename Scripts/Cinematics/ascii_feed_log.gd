extends "res://Scripts/Cinematics/feed_text.gd"
## The terminal of a feed window, drawn with the game's font like the rest of feed_text.gd (this
## node also draws its title and labels): a header command, typed while the window prints,
## then a fake log streaming below it once the window has printed itself. First the boot_lines
## in order, then loop_lines picked at random forever, line after line at random intervals
## (sometimes in bursts), scrolling up like a terminal, with a blinking block cursor on its last
## row. When the feed's SYNC counter reaches 100, sync_lines go next and sync_lines_printed is
## emitted after the last one (Abduction.tscn opens the ship window with it).
##
## Lines (not translated, a sim readout):
## - starting with "$ ": a command, typed after the prompt at command_speed;
## - with {bar}: a progress bar that fills over progress_time;
## - the rest show whole.
## Placeholders: {t} seconds since the log started, {sync} the SYNC counter, {name} the
## pilot, {hex} 4 hex digits, {n} 2-9, {pct} 10-99, {f} 0.00-0.99, {hr} a heart rate that
## rises with SYNC, {epoch} / {loss} a training run that keeps learning, {ms} a frame time.

signal sync_lines_printed

const PROMPT: String = "adnex@sim:~$ "
const BAR_LENGTH: int = 10
## Queued after sync_lines: when it's reached, sync_lines_printed is emitted.
const SYNC_DONE: String = "\u0001"
## Queued after pushed lines: the log goes back to its usual pace there.
const HURRY_DONE: String = "\u0002"

enum State { IDLE, WAIT, TYPE, BAR, PAUSE }

@export_group("Terminal")
## The command at the top, typed (after the prompt) as soon as the window opens.
@export var header: String = "$ cat /sim/feeds/abduction"
## Baseline of the header's first letter (game pixels from the picture's top left); the log
## goes on below it, a line every line_height.
@export var header_position: Vector2 = Vector2(12, 36)
@export var line_height: float = 11.0
## Lines of the log under the header (its last one is the cursor's).
@export var log_rows: int = 13
## The block cursor (game pixels) and its blink.
@export var cursor_size: Vector2 = Vector2(5, 7)
@export var cursor_blink: float = 0.5
## Widest a log line is drawn (game pixels; longer ones are cut, the header never), for a
## terminal that shares the window with something else; 0 = no limit.
@export var line_max_width: float = 0.0
## Seconds after the print before the first line.
@export var start_delay: float = 0.6
## Random wait between lines (min, max seconds).
@export var line_interval: Vector2 = Vector2(0.15, 0.8)
## Chance that the next wait is a short one (a burst of lines).
@export_range(0.0, 1.0) var burst_chance: float = 0.3
@export var burst_interval: Vector2 = Vector2(0.04, 0.1)
## Characters per second of a typed command, and the pause before it runs.
@export var command_speed: float = 30.0
@export var command_pause: float = 0.35
## Seconds a {bar} line takes to fill.
@export var progress_time: float = 1.2
@export var boot_lines: PackedStringArray = [
	"[{t}] sim: cold boot, build 2027.12",
	"[{t}] mem: 65536 MiB ok",
	"[{t}] adnex0: neural bus found",
	"[{t}] adnex0: probing subject...",
	"[{t}] subject: {name}",
	"[{t}] subject: hr {hr} bpm, vitals ok",
	"mount /sim/arenas {bar}",
	"[{t}] [ OK ] arena_01 mounted",
	"[{t}] [WARN] arena_02: locked",
	"[{t}] [WARN] arena_03: locked",
	"[{t}] [WARN] arena_04: corrupted",
	"$ simflow attach --subject",
	"[{t}] simflow: capturing reflexes",
]
@export var loop_lines: PackedStringArray = [
	"[{t}] sync: {sync}%",
	"[{t}] simflow: epoch {epoch} loss {loss}",
	"[{t}] eeg: alpha {f} beta {f}",
	"[{t}] subject: hr {hr} bpm",
	"[{t}] mem: page 0x{hex} -> sim",
	"[{t}] cortex: map 0x{hex}-0x{hex}",
	"[{t}] [WARN] subject resisting ({pct}%)",
	"[{t}] [ OK ] block 0x{hex} copied",
	"[{t}] stress {f}  fear {f}",
	"upload cortex.img {bar}",
	"[{t}] spawn: saw x{n} queued",
	"[{t}] spawn: ship_enemy x{n} queued",
	"[{t}] ship_01: hull ok, laser ok",
	"[{t}] [ERR ] dream fragment rejected",
	"[{t}] gpu0: {ms} ms/frame",
	"[{t}] simflow: reflex 0.{n}s learned",
	"$ simflow status",
	"$ tail -f /var/log/subject",
]
@export var sync_lines: PackedStringArray = [
	"[{t}] sync: 100% - link established",
	"$ open /sim/models/ship_01.obj",
]

var _state: State = State.IDLE
var _timer: float = 0.0
var _time: float = 0.0
var _queue: PackedStringArray = PackedStringArray()
## What each row of the log shows.
var _lines: PackedStringArray = PackedStringArray()
var _row: int = 0
## The line being written: its text (a command with its prompt), and for a bar its two halves.
var _line: String = ""
var _bar_prefix: String = ""
var _bar_suffix: String = ""
var _typed: float = 0.0
var _recent: Array[int] = []
var _epoch: int = 0
var _hurry: bool = false
var _header_typed: float = 0.0
var _clock: float = 0.0


func _ready() -> void:
	super()
	if _feed == null:
		return
	_lines.resize(maxi(log_rows, 1))
	_lines.fill("")
	_feed.add_glitch_rows(_row_of(header_position.y),
			_row_of(_line_y(_lines.size() - 1)) - _row_of(header_position.y) + 1)
	_feed.revealed.connect(_on_revealed)
	_feed.counter_finished.connect(_on_sync)


func _process(delta: float) -> void:
	super(delta)
	if _feed == null:
		return
	_clock += delta
	if _feed.is_open():
		_header_typed += command_speed * delta
	if _state == State.IDLE:
		return
	_time += delta
	match _state:
		State.WAIT:
			_timer -= delta
			if _timer <= 0.0:
				_next_line()
		State.TYPE:
			_typed += command_speed * delta
			var shown: int = mini(PROMPT.length() + floori(_typed), _line.length())
			_set_row(_line.left(shown))
			if shown >= _line.length():
				_state = State.PAUSE
				_timer = command_pause
		State.PAUSE:
			_timer -= delta
			if _timer <= 0.0:
				_new_line()
		State.BAR:
			_typed += delta
			var progress: float = clampf(_typed / maxf(progress_time, 0.01), 0.0, 1.0)
			_set_row(_bar_prefix + _bar(progress) + _bar_suffix)
			if progress >= 1.0:
				_new_line()


func _draw() -> void:
	super()
	if _feed == null or not _feed.is_open():
		return
	var shown_header: String = _header_text().left(PROMPT.length() + floori(_header_typed))
	_draw_text(header_position, shown_header)
	var cursor_at: Vector2 = header_position + Vector2(_text_width(shown_header) + 1.0, 0.0)
	if _state != State.IDLE:
		for row in _lines.size():
			_draw_text(Vector2(header_position.x, _line_y(row)), _fit(_lines[row]))
		cursor_at = Vector2(header_position.x + _text_width(_fit(_lines[_row])) + 1.0,
				_line_y(_row))
	if fmod(_clock, cursor_blink * 2.0) < cursor_blink:
		var block: Rect2 = Rect2(cursor_at + Vector2(_glitch_offset(cursor_at.y), -cursor_size.y),
				cursor_size)
		draw_rect(block.grow(glow_size * 0.5), glow_color)
		draw_rect(block, text_color)


## The text cut to line_max_width.
func _fit(text: String) -> String:
	if line_max_width <= 0.0:
		return text
	while not text.is_empty() and _text_width(text) > line_max_width:
		text = text.left(-1)
	return text


func _header_text() -> String:
	return PROMPT + header.substr(2) if header.begins_with("$ ") else header


func _line_y(row: int) -> float:
	return header_position.y + line_height * (row + 1)


## Lines pushed before the log started replace its boot_lines.
func _on_revealed() -> void:
	if _queue.is_empty():
		_queue = boot_lines.duplicate()
	_state = State.WAIT
	_timer = start_delay


## Writes lines before everything queued (or instead of it, with replace_queue) without the
## usual waits: the line being written finishes at once.
func push_lines(lines: PackedStringArray, replace_queue: bool = false) -> void:
	var queued: PackedStringArray = lines.duplicate()
	queued.append(HURRY_DONE)
	if not replace_queue:
		queued.append_array(_queue)
	_queue = queued
	if _state == State.IDLE:
		return
	_hurry = true
	match _state:
		State.WAIT:
			_timer = minf(_timer, line_interval.x)
		State.TYPE:
			_typed = float(_line.length())
		State.BAR:
			_typed = progress_time


## SYNC reached 100: sync_lines are pushed, and sync_lines_printed is emitted after them.
func _on_sync() -> void:
	if sync_lines.is_empty() or _state == State.IDLE:
		sync_lines_printed.emit()
		return
	var lines: PackedStringArray = sync_lines.duplicate()
	lines.append(SYNC_DONE)
	push_lines(lines)


func _next_line() -> void:
	_take_markers()
	var template: String
	if not _queue.is_empty():
		template = _queue[0]
		_queue.remove_at(0)
	else:
		template = _pick_loop_line()
	_typed = 0.0
	if template.begins_with("$ "):
		_line = PROMPT + _fill(template.substr(2))
		_state = State.TYPE
		_set_row(PROMPT)
	elif template.contains("{bar}"):
		var halves: PackedStringArray = template.split("{bar}", true, 1)
		_bar_prefix = _fill(halves[0])
		_bar_suffix = _fill(halves[1])
		_state = State.BAR
		_set_row(_bar_prefix + _bar(0.0) + _bar_suffix)
	else:
		_set_row(_fill(template))
		_new_line()


## Ends the current row: the cursor goes to the next one, scrolling when it was the last.
func _new_line() -> void:
	_row += 1
	if _row >= _lines.size():
		_row = _lines.size() - 1
		_lines.remove_at(0)
		_lines.append("")
	_take_markers()
	_state = State.WAIT
	if _hurry:
		_timer = line_interval.x
	elif randf() < burst_chance:
		_timer = randf_range(burst_interval.x, burst_interval.y)
	else:
		_timer = randf_range(line_interval.x, line_interval.y)


## Handles the markers at the front of the queue (they aren't lines).
func _take_markers() -> void:
	while not _queue.is_empty() and (_queue[0] == SYNC_DONE or _queue[0] == HURRY_DONE):
		if _queue[0] == SYNC_DONE:
			sync_lines_printed.emit()
		else:
			_hurry = false
		_queue.remove_at(0)


## Shows text on the cursor's row.
func _set_row(text: String) -> void:
	_lines[_row] = text


## '#' and '-' are as wide as each other in the font, so the bar keeps its width as it fills.
func _bar(progress: float) -> String:
	var filled: int = floori(progress * BAR_LENGTH)
	return "[%s%s] %d%%" % ["#".repeat(filled), "-".repeat(BAR_LENGTH - filled),
			roundi(progress * 100.0)]


## A loop line not among the last few picked.
func _pick_loop_line() -> String:
	if loop_lines.is_empty():
		return ""
	var index: int = randi() % loop_lines.size()
	for attempt in 8:
		if not _recent.has(index):
			break
		index = randi() % loop_lines.size()
	_recent.append(index)
	if _recent.size() > mini(4, loop_lines.size() - 1):
		_recent.remove_at(0)
	return loop_lines[index]


## The template with its placeholders filled in (each {f}, {hex}... gets its own value).
func _fill(template: String) -> String:
	var sync: int = _feed.get_sync()
	var text: String = template
	text = text.replace("{t}", "%.2f" % _time)
	text = text.replace("{sync}", "%03d" % sync)
	text = text.replace("{name}", pilot_name())
	text = text.replace("{hr}", str(92 + roundi(sync * 0.4) + randi_range(0, 6)))
	text = text.replace("{ms}", "%.1f" % randf_range(15.4, 17.2))
	if text.contains("{epoch}") or text.contains("{loss}"):
		_epoch += 1
		text = text.replace("{epoch}", str(_epoch))
		text = text.replace("{loss}", "%.4f" % (2.3 * exp(-_epoch * 0.12) + randf() * 0.01))
	text = _replace_each(text, "{hex}", func() -> String: return "%04x" % randi_range(0, 0xffff))
	text = _replace_each(text, "{f}", func() -> String: return "%.2f" % randf())
	text = _replace_each(text, "{n}", func() -> String: return str(randi_range(2, 9)))
	text = _replace_each(text, "{pct}", func() -> String: return str(randi_range(10, 99)))
	return text


## Replaces each key in the text, one by one, with a new value from make.
func _replace_each(text: String, key: String, make: Callable) -> String:
	var at: int = text.find(key)
	while at >= 0:
		var value: String = make.call()
		text = text.substr(0, at) + value + text.substr(at + key.length())
		at = text.find(key, at + value.length())
	return text
