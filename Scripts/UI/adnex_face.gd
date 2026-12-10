extends Control
## ADNEX's face in the HUD's bottom-left corner, Doom style. A small window pops up only
## when the soldier reacts to something: the player's shots destroying an enemy
## (GameManager.enemy_shot) and the death (the player's `died` signal). The dash had its own
## reaction (the sheet's second row, the `dash` animation, still in the scene), removed
## because it popped up too often.
## It plays that reaction (an animation of Face's SpriteFrames, from
## Assets/Sprites/AdnexFace/adnex_face.png), holds its last frame and closes again.
##
## The window opens like the feed windows of the cinematics: a 1 px outline growing from the
## middle in steps, then the face prints from the top. Everything is drawn in celeste and
## turned to the arena's colour (the frame here, the face in Shaders/adnex_face.gdshader,
## which adds the neon halo too); both have their own material, so the HUD's ArenaTint
## leaves them alone. PC only: freed with mobile_mode_active and on web.
##
## The art is drawn in tools/adnex_face/adnex_face.ase (one row per reaction, one cell per
## frame, each cell the face plus a 2 px black margin for the halo).

## Reactions (animation names in Face's SpriteFrames) and their priority: a reaction
## replaces the one on screen only if it's at least as important.
const PRIORITY: Dictionary = {&"shoot": 1, &"death": 3}

enum State { CLOSED, OPENING, PRINTING, SHOWING, CLOSING }

## Black space between the face's cells and the window's 1 px frame.
@export var padding: int = 0
## Seconds the last frame of a reaction stays up before the window closes. The death stays
## until the scene reloads.
@export var hold_time: float = 0.9
## The opening (and closing): the outline grows from the middle in this many steps.
@export var open_steps: int = 3
@export var open_time: float = 0.12
## Then the face prints from the top in this many steps.
@export var print_steps: int = 4
@export var print_time: float = 0.1
## Colour of the window's frame, in celeste like the face (turned to the arena's colour).
@export var frame_color: Color = Color("2bffff")
## Alpha of the faint outline just outside the frame (its halo).
@export var halo_alpha: float = 0.25
## Saturation boost of the face and its frame per arena (index = arena index, 0-1, missing
## = 0): pushes the light shades (the visors' highlight) towards the pure arena colour.
## Arena 3 only: without it its red (face and frame) read as pink under the CRT's brightness.
@export var saturation_boost_by_arena: Array[float] = [0.0, 0.0, 0.85, 0.0]
## Gamma on the face's brightness per arena (index = arena index, missing = 1): below 1
## lifts the dark shades.
@export var value_gamma_by_arena: Array[float] = [1.0, 1.0, 1.0, 1.0]
## Arenas where the shader darkens the face by the sheet's brightness instead of by its
## celeste colour (index = arena index, missing = off). The colour multiply is the look of
## arenas 1 and 2, but in arena 3's red it keeps only the sheet's red channel, almost 0, and
## the face went black.
@export var darken_by_brightness_by_arena: Array[bool] = [false, false, true, false]

var _state: State = State.CLOSED
## Seconds in the current state (real time, not slowed by the time warp or the scanner).
var _time: float = 0.0
var _hold_left: float = 0.0
var _reaction: StringName = &""
var _face_size: Vector2 = Vector2.ZERO
var _box_size: Vector2 = Vector2.ZERO
var _frame_rgb: Color = Color.WHITE

@onready var _screen: Control = $Screen
@onready var _face: AnimatedSprite2D = $Screen/Face


func _ready() -> void:
	# Phones (and forced mobile mode) have the touch controls in the corners; the web build
	# is kept light
	if GameManager.mobile_mode_active or OS.has_feature("web") or GameManager.force_web_mode:
		set_process(false)
		queue_free()
		return
	# The HUD runs while paused (hud.gd sets PROCESS_MODE_ALWAYS); the face (and its
	# AnimatedSprite2D, which inherits it) stops with the game
	process_mode = Node.PROCESS_MODE_PAUSABLE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.clip_contents = true

	var shift: float = GameManager.get_arena_ui_hue_shift()
	var arena: int = GameManager.current_arena_index
	var boost: float = 0.0
	if arena >= 0 and arena < saturation_boost_by_arena.size():
		boost = clampf(saturation_boost_by_arena[arena], 0.0, 1.0)
	_frame_rgb = Color.from_hsv(fposmod(frame_color.h + shift / 360.0, 1.0),
			lerpf(frame_color.s, 1.0, boost), frame_color.v, frame_color.a)
	var face_material: ShaderMaterial = _face.material as ShaderMaterial
	if face_material:
		face_material.set_shader_parameter("hue_shift_degrees", shift)
		face_material.set_shader_parameter("saturation_boost", boost)
		var gamma: float = 1.0
		if arena >= 0 and arena < value_gamma_by_arena.size():
			gamma = clampf(value_gamma_by_arena[arena], 0.2, 1.0)
		face_material.set_shader_parameter("value_gamma", gamma)
		var by_brightness: bool = arena >= 0 and arena < darken_by_brightness_by_arena.size() \
				and darken_by_brightness_by_arena[arena]
		face_material.set_shader_parameter("darken_by_brightness", by_brightness)

	_face_size = _frame_size()
	var border: float = padding + 1.0
	_box_size = _face_size + Vector2(border, border) * 2.0
	# Anchored to the bottom-left corner; its place is the one set in the editor (the
	# bottom-left of the node's rect), only the size comes from the face
	offset_right = offset_left + _box_size.x
	offset_top = offset_bottom - _box_size.y
	_screen.position = Vector2(border, border)
	_screen.size = Vector2(_face_size.x, 0.0)
	_face.centered = false
	_face.position = Vector2.ZERO
	_set_state(State.CLOSED)

	GameManager.enemy_shot.connect(_on_enemy_shot)
	_connect_player.call_deferred()


## Plays a reaction (see PRIORITY), opening the window if it's closed.
func react(reaction: StringName) -> void:
	if not is_inside_tree() or not PRIORITY.has(reaction):
		return
	if _face.sprite_frames == null or not _face.sprite_frames.has_animation(reaction):
		return
	var on_screen: bool = _state != State.CLOSED and _state != State.CLOSING
	if on_screen and _reaction != &"":
		if PRIORITY[reaction] < PRIORITY[_reaction]:
			return
		# The same reaction again: replayed once it has finished, so a burst of hits doesn't
		# keep restarting it; meanwhile it only keeps the window up
		if reaction == _reaction and _face.is_playing():
			_hold_left = hold_time
			return
	_reaction = reaction
	_hold_left = hold_time
	match _state:
		State.CLOSED:
			if reaction == &"death":
				# The death is short (the scene reloads): no opening, straight up
				_show_now()
			else:
				_set_state(State.OPENING)
		State.CLOSING:
			_show_now()
		State.PRINTING, State.SHOWING:
			_play(reaction)
		State.OPENING:
			pass  # plays when the face starts printing


func _process(delta: float) -> void:
	var dt: float = delta / Engine.time_scale if Engine.time_scale > 0.0 else delta
	_time += dt
	match _state:
		State.OPENING:
			if _time >= open_time:
				_set_state(State.PRINTING)
				_play(_reaction)
		State.PRINTING:
			var steps: int = maxi(print_steps, 1)
			var step: int = mini(int(_time / maxf(print_time, 0.001) * steps) + 1, steps)
			_screen.size.y = ceilf(_face_size.y * step / steps)
			if _time >= print_time:
				_set_state(State.SHOWING)
		State.SHOWING:
			if not _face.is_playing() and _reaction != &"death":
				_hold_left -= dt
				if _hold_left <= 0.0:
					_reaction = &""
					_set_state(State.CLOSING)
		State.CLOSING:
			if _time >= open_time:
				_set_state(State.CLOSED)
	# The face animates in real time too
	if _face.is_playing() and Engine.time_scale > 0.0:
		_face.speed_scale = 1.0 / Engine.time_scale
	queue_redraw()


func _draw() -> void:
	if _state == State.CLOSED:
		return
	var rect: Rect2 = _outline_rect()
	# See-through while it opens or closes (only the outline), black while it's open
	if _state != State.OPENING and _state != State.CLOSING:
		draw_rect(rect, Color.BLACK)
	_draw_outline(rect.grow(1.0), Color(_frame_rgb, halo_alpha))
	_draw_outline(rect, _frame_rgb)


## The outline's rect: growing from the middle in whole steps while it opens, shrinking
## while it closes, the whole window otherwise.
func _outline_rect() -> Rect2:
	var amount: float = 1.0
	if _state == State.OPENING or _state == State.CLOSING:
		var steps: int = maxi(open_steps, 1)
		var step: int = mini(int(_time / maxf(open_time, 0.001) * steps) + 1, steps)
		amount = float(step) / steps if _state == State.OPENING else 1.0 - float(step - 1) / steps
	var rect_size: Vector2 = (_box_size * amount).round().max(Vector2(3.0, 3.0))
	return Rect2(((_box_size - rect_size) / 2.0).round(), rect_size)


## A 1 px outline made of four filled strips (crisp at any window scale).
func _draw_outline(rect: Rect2, color: Color) -> void:
	var p: Vector2 = rect.position
	var s: Vector2 = rect.size
	draw_rect(Rect2(p, Vector2(s.x, 1.0)), color)
	draw_rect(Rect2(p.x, p.y + s.y - 1.0, s.x, 1.0), color)
	draw_rect(Rect2(p.x, p.y + 1.0, 1.0, s.y - 2.0), color)
	draw_rect(Rect2(p.x + s.x - 1.0, p.y + 1.0, 1.0, s.y - 2.0), color)


func _set_state(state: State) -> void:
	_state = state
	_time = 0.0
	_screen.visible = state == State.PRINTING or state == State.SHOWING
	if state == State.PRINTING:
		_screen.size.y = 0.0
	if state == State.CLOSED or state == State.CLOSING:
		_face.stop()
	set_process(state != State.CLOSED)
	queue_redraw()


## Straight to the open window with the whole face (the death, or a reaction while closing).
func _show_now() -> void:
	_set_state(State.SHOWING)
	_screen.size.y = _face_size.y
	_play(_reaction)


func _play(reaction: StringName) -> void:
	_face.stop()
	_face.play(reaction)


## Size of one cell of the sheet (all the reactions' frames have the same size).
func _frame_size() -> Vector2:
	var frames: SpriteFrames = _face.sprite_frames
	if frames:
		for reaction: StringName in PRIORITY:
			if frames.has_animation(reaction) and frames.get_frame_count(reaction) > 0:
				return frames.get_frame_texture(reaction, 0).get_size()
	return Vector2(51.0, 49.0)


func _connect_player() -> void:
	if not is_inside_tree():
		return
	var player: Node = get_tree().get_first_node_in_group("player")
	if player == null:
		return
	if player.has_signal("died"):
		player.died.connect(_on_player_died)


func _on_enemy_shot() -> void:
	# GameManager's signal still reaches this node for a frame while the scene reloads
	if is_inside_tree():
		react(&"shoot")


func _on_player_died() -> void:
	react(&"death")
