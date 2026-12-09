extends Node
## The ending's arena selector (Scenes/ending.tscn), the commander changing the simulation's
## arena with a finger. A child of the feed window (a Sprite2D with ascii_feed.gd), it stamps
## the map of the arena just won (GameManager.current_arena_index) into the card between the
## window's < and > arrows. Once the window has printed, the commander's hand (a Sprite2D child
## of the window with the ascii_feed material in alpha_mask mode; frames: pointing, pressing)
## comes up from below the screen and presses >. Then:
## - the arrow lights up as a solid block;
## - rings spread from the fingertip, in inverse video over the window and as bright waves over
##   the sea (feed_waves.gdshader);
## - the fake log gets touch_lines and the HUD box shows the operator's input;
## - the map slides out to the left and the next arena's slides in;
## - its LOAD bar fills (the window's SYNC counter), and on an arena with laser guns
##   (gun_arenas) two guns patrol its walls and now and then charge and fire across the room.
## The hand goes back down after the press. Everything moves in whole cells, like the rest of
## the feed.

const AsciiFeed = preload("res://Scripts/Cinematics/ascii_feed.gd")
const CELL := Vector2i(4, 6)

enum Step { WAIT, RISE, HOVER, PRESS, LEAVE, DONE }

@export_group("Selector")
## The arenas' maps (ASCII pictures of map_rect.size cells, made by the feed kit from the arena
## backgrounds), by arena index: the one just won slides out, the next one in.
@export var maps: Array[Texture2D] = []
## Where the maps go in the window (cells).
@export var map_rect: Rect2i = Rect2i(33, 5, 28, 13)
## The cells of the > arrow the hand presses.
@export var next_arrow: Rect2i = Rect2i(63, 7, 3, 9)
## Row of the page dots under the card, one per arena (the shown one a block); -1 = none.
@export var dots_row: int = 19
@export var arena_count: int = 4
## The labels under the card (a feed_text.gd child of the window): the arena's name (the
## format gets its number) and its status, before the press, while it loads and after.
@export var selector_text: Node2D
@export var name_format: String = "ARENA %02d"
@export var status_before: String = "CLEARED"
@export var status_loading: String = "LOAD {bar} {sync}%"
@export var status_after: String = "ONLINE"

@export_group("Hand")
## A Sprite2D child of the window (centered off, hframes 2: pointing, pressing).
@export var hand: Sprite2D
## The hand's top left while it presses (picture pixels of the window): its fingertip on >.
@export var hand_press_position: Vector2i = Vector2i(232, 60)
## Rows of cells below that it comes up from (out of the screen).
@export var hand_travel_rows: int = 28
## The fingertip in the hand's frame (picture pixels): where the ripples start.
@export var fingertip: Vector2 = Vector2(27, 17)
## Seconds after the window has printed before the hand comes in, and its moves.
@export var hand_delay: float = 1.0
@export var hand_rise_time: float = 0.8
@export var hand_hover_time: float = 0.25
@export var press_time: float = 0.4
@export var hand_leave_time: float = 0.7

@export_group("Switch")
## Seconds the pressed arrow stays lit.
@export var flash_time: float = 0.3
## Seconds from the press to the slide, the slide's length and the empty cells between maps.
@export var slide_delay: float = 0.15
@export var slide_time: float = 0.6
@export var slide_gap: int = 3
## The window's ripple: picture pixels per second, and how far it goes.
@export var ripple_speed: float = 240.0
@export var ripple_max_radius: float = 320.0
## The sea (a ColorRect with feed_waves.gdshader), rippled from the fingertip.
@export var waves: CanvasItem
## The terminal (ascii_feed_log.gd): touch_lines replace what it had queued, loop_lines_after
## become its loop lines and hud_after_press its labels (the HUD box).
@export var feed_log: Node2D
@export var touch_lines: PackedStringArray = []
@export var loop_lines_after: PackedStringArray = []
@export var hud_after_press: PackedStringArray = []
@export var touch_sound: AudioStream
@export var touch_volume_db: float = -8.0

@export_group("Laser guns")
## Arena indices whose map gets the laser guns.
@export var gun_arenas: PackedInt32Array = [1]
## Map cells: the columns of the left and right gun, and the rows they patrol between.
@export var gun_columns: Vector2i = Vector2i(5, 20)
@export var gun_rows: Vector2i = Vector2i(2, 8)
@export var gun_step_time: float = 0.35
## Random wait between shots (min, max seconds), and a shot's charge and beam.
@export var gun_fire_interval: Vector2 = Vector2(1.2, 2.8)
@export var gun_charge_time: float = 0.5
@export var gun_fire_time: float = 0.2

var _feed: AsciiFeed
var _from: int = 0
var _to: int = 1
var _map_from: Image
var _map_to: Image
## The map in the card now (what the guns' cells are restored from).
var _shown_map: Image
var _step: Step = Step.WAIT
var _step_time: float = 0.0
## Seconds since the press; below 0 = not yet.
var _touch_time: float = -1.0
var _touch_point: Vector2 = Vector2.ZERO
var _flash_left: float = 0.0
var _slide_offset: int = -1
var _slid: bool = false
var _window_ripple: bool = false
var _waves_material: ShaderMaterial
var _waves_life: float = 0.0
var _sound: AudioStreamPlayer
## Each gun: {col, row, dir}.
var _guns: Array[Dictionary] = []
var _gun_step_timer: float = 0.0
var _fire_timer: float = 0.0
var _charging: int = -1
var _charge_left: float = 0.0
var _beam_left: float = 0.0
var _beam: Rect2i = Rect2i()


func _ready() -> void:
	_feed = get_parent() as AsciiFeed
	if _feed == null:
		push_warning("arena_select_feed.gd goes under a Sprite2D with ascii_feed.gd: "
				+ str(get_path()))
		return
	_from = clampi(GameManager.current_arena_index, 0, maxi(maps.size() - 2, 0))
	_to = _from + 1
	_map_from = _map_image(_from)
	_map_to = _map_image(_to)
	_shown_map = _map_from
	if hand != null:
		hand.visible = false
	if waves != null and waves.material is ShaderMaterial:
		_waves_material = waves.material
		var life: Variant = _waves_material.get_shader_parameter("ripple_life")
		_waves_life = life if life != null else 2.4
	if touch_sound != null:
		_sound = AudioStreamPlayer.new()
		_sound.stream = touch_sound
		_sound.volume_db = touch_volume_db
		_sound.bus = &"SFX"
		add_child(_sound)
	_set_labels(_from, status_before)
	_feed.preparing.connect(_on_preparing)
	_feed.revealed.connect(_on_revealed)
	_feed.counter_finished.connect(_on_loaded)
	set_process(false)


func _process(delta: float) -> void:
	_step_time += delta
	match _step:
		Step.WAIT:
			if _step_time >= hand_delay and hand != null:
				hand.visible = true
				hand.frame = 0
				_place_hand(1.0)
				_next_step(Step.RISE)
		Step.RISE:
			var t: float = clampf(_step_time / maxf(hand_rise_time, 0.01), 0.0, 1.0)
			_place_hand(1.0 - ease(t, 0.4))
			if t >= 1.0:
				_next_step(Step.HOVER)
		Step.HOVER:
			if _step_time >= hand_hover_time:
				_press()
				_next_step(Step.PRESS)
		Step.PRESS:
			if _step_time >= press_time:
				hand.frame = 0
				_next_step(Step.LEAVE)
		Step.LEAVE:
			var t: float = clampf(_step_time / maxf(hand_leave_time, 0.01), 0.0, 1.0)
			_place_hand(ease(t, 2.2))
			if t >= 1.0:
				hand.visible = false
				_next_step(Step.DONE)
	_update_touch(delta)
	_update_guns(delta)


func _map_image(index: int) -> Image:
	if index < 0 or index >= maps.size() or maps[index] == null:
		return null
	var image: Image = maps[index].get_image()
	image.convert(Image.FORMAT_RGBA8)
	return image


func _on_preparing() -> void:
	_stamp_map(_map_from, 0, map_rect.size.x)
	_write_dots(_from)


func _on_revealed() -> void:
	_step_time = 0.0
	set_process(true)


## The new map's LOAD bar is full.
func _on_loaded() -> void:
	if _slid:
		_set_labels(_to, status_after)


func _next_step(step: Step) -> void:
	_step = step
	_step_time = 0.0


## Puts the hand between its press position (0) and below the screen (1), in whole rows.
func _place_hand(away: float) -> void:
	var top: int = hand_press_position.y + roundi(away * hand_travel_rows) * CELL.y
	hand.position = Vector2(hand_press_position.x, top) - _feed.texture.get_size() * 0.5


func _press() -> void:
	hand.frame = 1
	_touch_time = 0.0
	_touch_point = Vector2(hand_press_position) + fingertip
	_window_ripple = true
	_flash_arrow(true)
	_flash_left = flash_time
	_feed.glitch_now()
	if _sound != null:
		_sound.play()
	if _waves_material != null:
		_waves_material.set_shader_parameter("ripple_center", _waves_point(_touch_point))
	if feed_log != null:
		if not touch_lines.is_empty():
			feed_log.call("push_lines", touch_lines, true)
		if not loop_lines_after.is_empty():
			feed_log.set("loop_lines", loop_lines_after)
		if not hud_after_press.is_empty():
			feed_log.set("label_texts", hud_after_press)


## A point of the window (picture pixels) in the sea's own coordinates.
func _waves_point(point: Vector2) -> Vector2:
	var on_screen: Vector2 = _feed.get_global_transform_with_canvas() * (point
			- _feed.texture.get_size() * 0.5)
	return waves.get_global_transform_with_canvas().affine_inverse() * on_screen


func _update_touch(delta: float) -> void:
	if _touch_time < 0.0:
		return
	_touch_time += delta
	if _window_ripple:
		var radius: float = floorf(_touch_time * 24.0) / 24.0 * ripple_speed
		_window_ripple = radius < ripple_max_radius
		_feed.set_ripple(_touch_point, radius if _window_ripple else -1.0)
	if _waves_material != null and _touch_time <= _waves_life + delta:
		_waves_material.set_shader_parameter("ripple_time",
				_touch_time if _touch_time < _waves_life else -1.0)
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			_flash_arrow(false)
	if not _slid and _touch_time >= slide_delay:
		var total: int = map_rect.size.x + slide_gap
		var t: float = clampf((_touch_time - slide_delay) / maxf(slide_time, 0.01), 0.0, 1.0)
		var offset: int = roundi(ease(t, -1.8) * total)
		if offset != _slide_offset:
			if _slide_offset < 0:
				_feed.forget_stars(map_rect)
			_slide_offset = offset
			_draw_slide(offset)
		if offset >= total:
			_on_slid()


## The old map moved offset cells to the left, then slide_gap empty cells, then the new one.
func _draw_slide(offset: int) -> void:
	var width: int = map_rect.size.x
	if offset < width:
		_stamp_map(_map_from, offset, width - offset)
	var gap_start: int = maxi(width - offset, 0)
	var gap_end: int = clampi(width - offset + slide_gap, 0, width)
	if gap_end > gap_start:
		for row in map_rect.size.y:
			_feed.write_text(map_rect.position + Vector2i(gap_start, row),
					" ".repeat(gap_end - gap_start))
	var shown: int = mini(offset - slide_gap, width)
	if shown > 0:
		_stamp_map(_map_to, 0, shown, width - shown)


## Stamps columns [first, first + count) of a map at column at of the card.
func _stamp_map(image: Image, first: int, count: int, at: int = 0) -> void:
	if image == null or count <= 0:
		return
	_feed.stamp(image, Rect2i(first, 0, count, map_rect.size.y),
			map_rect.position + Vector2i(at, 0))


func _on_slid() -> void:
	_slid = true
	_shown_map = _map_to
	_set_labels(_to, status_loading)
	_write_dots(_to)
	_feed.start_counter()
	_feed.glitch_now()
	if gun_arenas.has(_to) and _shown_map != null:
		_start_guns()


func _set_labels(index: int, status: String) -> void:
	if selector_text != null:
		selector_text.set("label_texts", PackedStringArray([name_format % (index + 1), status]))


func _write_dots(current: int) -> void:
	if dots_row < 0 or arena_count <= 0:
		return
	var first: int = map_rect.position.x + floori(map_rect.size.x / 2.0) - (arena_count - 1)
	for i in arena_count:
		_feed.write_text(Vector2i(first + i * 2, dots_row), "■" if i == current else ".")


## The pressed arrow as a solid block (each row filled up to its ink), or back as drawn.
func _flash_arrow(on: bool) -> void:
	if not on:
		_feed.restore(next_arrow)
		return
	for row in next_arrow.size.y:
		var last: int = -1
		for col in next_arrow.size.x:
			if _feed.has_ink(next_arrow.position + Vector2i(col, row)):
				last = col
		if last >= 0:
			_feed.write_text(next_arrow.position + Vector2i(0, row), "█".repeat(last + 1))


func _start_guns() -> void:
	_guns = [
		{"col": gun_columns.x, "row": randi_range(gun_rows.x, gun_rows.y), "dir": 1},
		{"col": gun_columns.y, "row": randi_range(gun_rows.x, gun_rows.y), "dir": -1},
	]
	for gun in _guns:
		_draw_gun(gun, true)
	_gun_step_timer = gun_step_time
	_fire_timer = randf_range(gun_fire_interval.x, gun_fire_interval.y) * 0.5


func _update_guns(delta: float) -> void:
	if _guns.is_empty():
		return
	if _beam_left > 0.0:
		_beam_left -= delta
		if _beam_left <= 0.0:
			_restore_map(_beam)
			for gun in _guns:
				_draw_gun(gun, true)
		return
	if _charging >= 0:
		_charge_left -= delta
		_draw_gun(_guns[_charging], fmod(_charge_left, 0.12) < 0.06)
		if _charge_left <= 0.0:
			_fire(_guns[_charging])
			_charging = -1
		return
	_gun_step_timer -= delta
	if _gun_step_timer <= 0.0:
		_gun_step_timer = gun_step_time
		for gun in _guns:
			_draw_gun(gun, false)
			if gun.row + gun.dir < gun_rows.x or gun.row + gun.dir > gun_rows.y:
				gun.dir = -gun.dir
			gun.row += gun.dir
			_draw_gun(gun, true)
	_fire_timer -= delta
	if _fire_timer <= 0.0:
		_fire_timer = randf_range(gun_fire_interval.x, gun_fire_interval.y)
		_charging = randi() % _guns.size()
		_charge_left = gun_charge_time


## A beam across the room on the gun's row, to the other gun's column.
func _fire(gun: Dictionary) -> void:
	var from: int = mini(gun_columns.x, gun_columns.y) + 1
	var to: int = maxi(gun_columns.x, gun_columns.y) - 1
	_beam = Rect2i(from, gun.row, to - from + 1, 1)
	_feed.write_text(map_rect.position + _beam.position, "─".repeat(_beam.size.x))
	_draw_gun(gun, true)
	_beam_left = gun_fire_time


func _draw_gun(gun: Dictionary, shown: bool) -> void:
	var cell: Vector2i = Vector2i(gun.col, gun.row)
	if shown:
		_feed.write_text(map_rect.position + cell, "■")
	else:
		_restore_map(Rect2i(cell, Vector2i.ONE))


## Puts map cells back as the map draws them.
func _restore_map(cells: Rect2i) -> void:
	if _shown_map != null:
		_feed.stamp(_shown_map, cells, map_rect.position + cells.position)
