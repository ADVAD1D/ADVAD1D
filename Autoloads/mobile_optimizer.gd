extends Node
## Autoload: MobileOptimizer
## Optimizes the game for Android/iOS by detecting the platform, enabling mobile mode,
## and capping the framerate to prevent thermal throttling and battery drain.
##
## Enemy light budget (mobile_mode_active only): every PointLight2D of an enemy or a
## projectile (enemy lasers, ships, saws, asteroids, laser guns, bosses, player lasers)
## stays in its scene, but:
## - shadows off, nearest filtering and a smaller lit area (enemy_light_scale);
## - only the enemy_light_budget lights closest to the camera are enabled at a time, the
##   rest are switched off (never freed) until they are among the closest again.
## In gl_compatibility every 2D light on screen is looped over by every pixel of the items it
## touches, the full-screen arena background included, so 30 lasers on screen made the
## whole background 30 times more expensive: those were the frame spikes.
##
## VirtualJoystick touch persistence: death/timeout reloads destroy the old HUD and spawn a
## fresh VirtualJoystick while the player's thumb is still held on the glass. Without replaying
## that active touch onto the new VirtualJoystick, it resets to its initial position and
## ignores subsequent drags until the player lifts and presses again.

enum _TouchKind { NONE, SCREEN_TOUCH, MOUSE_BUTTON }

## Groups of the nodes whose lights are budgeted (the light can sit a few levels below).
const BUDGET_GROUPS: Array[StringName] = [
	&"enemy_laser", &"enemies", &"enemigos", &"saws", &"asteroides", &"bosses",
	&"laser_guns", &"lasers",
]
## How many parents up a light looks for one of those groups.
const BUDGET_SEARCH_DEPTH: int = 3
## Seconds between budget updates (cheap: a sort of a few dozen distances).
const BUDGET_UPDATE_INTERVAL: float = 0.1
const META_REGISTERED: StringName = &"_light_budget_registered"
const META_SCALED: StringName = &"_light_budget_scaled"
## Set while the budget keeps the light off (lights a script switched off stay off).
const META_BUDGET_OFF: StringName = &"_light_budget_off"
const META_JOYSTICK_HOOKED: StringName = &"_joystick_persistence_hooked"

## Enemy/projectile lights enabled at the same time on mobile.
@export var enemy_light_budget: int = 6
## Their lit area on mobile (texture_scale multiplier; fewer pixels to light).
@export var enemy_light_scale: float = 0.7

var _enemy_lights: Array[PointLight2D] = []
var _budget_timer: float = 0.0

var _raw_touch_positions: Dictionary = {}
var _raw_mouse_pos: Vector2 = Vector2.ZERO
var _pending_kind: _TouchKind = _TouchKind.NONE
var _pending_touch_index: int = -1
var _pending_device: int = 0
var _pending_press_pos: Vector2 = Vector2.ZERO

var _joystick_active: bool = false
var _joystick_kind: _TouchKind = _TouchKind.NONE
var _joystick_touch_index: int = -1
var _joystick_device: int = 0
var _joystick_press_pos: Vector2 = Vector2.ZERO
var _joystick_current_pos: Vector2 = Vector2.ZERO
var _restoring_joystick: bool = false


func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Detect if running on a mobile OS
	if OS.get_name() == "Android" or OS.get_name() == "iOS":
		# Automatically toggle the mobile controls on GameManager
		GameManager.mobile_mode_active = true

	apply_performance_settings()
	get_tree().node_added.connect(_on_node_added)
	get_tree().scene_changed.connect(_on_scene_changed)
	GameManager.pause.connect(_on_pause_changed)
	for node in get_tree().root.find_children("*", "VirtualJoystick", true, false):
		_hook_virtual_joystick(node as VirtualJoystick)


## Applies framerate and performance settings based on the current mobile mode
func apply_performance_settings():
	var is_web: bool = OS.has_feature("web")
	if GameManager.mobile_mode_active:
		if is_web:
			# Single-threaded Web exports rely on the browser's requestAnimationFrame loop.
			# Capping Engine.max_fps or raising physics_ticks_per_second on Web fights rAF
			# on the main thread and starves Godot's Stream audio mixer (causing choppy audio).
			Engine.max_fps = 0
			Engine.physics_ticks_per_second = ProjectSettings.get_setting("physics/common/physics_ticks_per_second", 60)
		else:
			# Limit the framerate to save battery, but only to a rate the screen can show evenly:
			# 60 on 60/120Hz panels, 90 on 90Hz, 72 on 144Hz... (60 FPS on a 90Hz panel judders)
			var paced_fps: int = _get_paced_fps()
			Engine.max_fps = paced_fps
			# One physics tick per rendered frame: movement done in _physics_process (player,
			# enemies) stays in step with movement done in _process (camera, lasers, asteroids)
			Engine.physics_ticks_per_second = paced_fps
			# Turn ON V-Sync to perfectly pace 60 FPS into 120Hz/90Hz compositors when Android UI overlays appear
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
			# Wake Lock: Prevent the screen from sleeping while playing
			DisplayServer.screen_set_keep_on(true)
		# Dynamically expand the viewport to fill Ultrawide screens without black bars
		get_tree().root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
		# Lights, the background shader and the CRT pass are paid per pixel: rendering at the
		# base resolution instead of the phone's native one cuts that cost many times over
		if GameManager.mobile_low_res_render:
			get_tree().root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		else:
			get_tree().root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	else:
		get_tree().root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		# 0 means unlimited FPS (or handled by Desktop V-Sync)
		Engine.max_fps = 0
		Engine.physics_ticks_per_second = ProjectSettings.get_setting("physics/common/physics_ticks_per_second", 60)
		if not is_web:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
			# Allow desktop monitors to sleep normally
			DisplayServer.screen_set_keep_on(false)

## Returns the lowest framerate >= 55 that divides the screen refresh rate evenly,
## so every frame stays on screen for the same number of refreshes.
func _get_paced_fps() -> int:
	var refresh_rate: float = DisplayServer.screen_get_refresh_rate()
	if refresh_rate < 30.0:
		# Unknown refresh rate (the engine returns -1)
		return 60
	var paced: float = refresh_rate
	var divisor: int = 2
	while refresh_rate / divisor >= 55.0:
		paced = refresh_rate / divisor
		divisor += 1
	return roundi(paced)


# --- Enemy light budget -------------------------------------------------------------

## Every node entering the tree: VirtualJoysticks are hooked for reload persistence, and
## enemy lights (including pooled lasers re-entering on each shot) join the light budget.
func _on_node_added(node: Node) -> void:
	if node is VirtualJoystick:
		_hook_virtual_joystick(node as VirtualJoystick)
		return
	if not GameManager.mobile_mode_active or not node is PointLight2D:
		return
	var light: PointLight2D = node
	if light.get_meta(META_REGISTERED, false) or not _belongs_to_budget(light):
		return
	light.set_meta(META_REGISTERED, true)
	light.shadow_enabled = false
	light.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if not light.get_meta(META_SCALED, false):
		light.set_meta(META_SCALED, true)
		light.texture_scale *= enemy_light_scale
	_enemy_lights.append(light)


func _belongs_to_budget(light: PointLight2D) -> bool:
	var node: Node = light.get_parent()
	for i in BUDGET_SEARCH_DEPTH:
		if node == null:
			return false
		for group: StringName in BUDGET_GROUPS:
			if node.is_in_group(group):
				return true
		node = node.get_parent()
	return false


func _process(delta: float) -> void:
	if get_tree().paused or _enemy_lights.is_empty():
		return
	_budget_timer -= delta
	if _budget_timer > 0.0:
		return
	_budget_timer = BUDGET_UPDATE_INTERVAL
	_update_light_budget()


## Enables the enemy_light_budget visible lights closest to the camera, switches the rest
## off. Freed lights and lights out of the tree (pooled lasers) leave the list; they join
## again when they come back.
func _update_light_budget() -> void:
	var center: Vector2 = _view_center()
	var candidates: Array = []
	for i in range(_enemy_lights.size() - 1, -1, -1):
		var light: PointLight2D = _enemy_lights[i]
		if not is_instance_valid(light):
			_enemy_lights.remove_at(i)
			continue
		if not light.is_inside_tree():
			light.set_meta(META_REGISTERED, false)
			_enemy_lights.remove_at(i)
			continue
		# Hidden (dying enemy, pooled laser) or switched off by its own script: not ours
		if not light.is_visible_in_tree():
			continue
		if not light.enabled and not light.get_meta(META_BUDGET_OFF, false):
			continue
		candidates.append([light.global_position.distance_squared_to(center), light])
	candidates.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in candidates.size():
		var light: PointLight2D = candidates[i][1]
		if i < enemy_light_budget:
			if not light.enabled:
				light.enabled = true
			light.set_meta(META_BUDGET_OFF, false)
		elif light.enabled:
			light.enabled = false
			light.set_meta(META_BUDGET_OFF, true)


## World position at the middle of the screen (the camera's, or the viewport's centre).
func _view_center() -> Vector2:
	var camera: Camera2D = get_viewport().get_camera_2d()
	if camera:
		return camera.get_screen_center_position()
	return get_viewport().get_visible_rect().size / 2.0


# --- VirtualJoystick touch persistence across death reloads -------------------------

func _hook_virtual_joystick(joystick: VirtualJoystick) -> void:
	if joystick == null:
		return
	if not joystick.get_meta(META_JOYSTICK_HOOKED, false):
		joystick.set_meta(META_JOYSTICK_HOOKED, true)
		joystick.gui_input.connect(_on_joystick_gui_input.bind(joystick))
		joystick.pressed.connect(_on_joystick_pressed)
	if _joystick_active and GameManager.mobile_mode_active:
		_restore_joystick_touch.call_deferred(joystick)


func _on_joystick_gui_input(event: InputEvent, joystick: VirtualJoystick) -> void:
	if _restoring_joystick:
		return
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.pressed:
			_pending_kind = _TouchKind.SCREEN_TOUCH
			_pending_touch_index = touch.index
			_pending_device = touch.device
			_pending_press_pos = _raw_touch_positions.get(
				touch.index,
				joystick.get_global_transform_with_canvas() * touch.position
			)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_pending_kind = _TouchKind.MOUSE_BUTTON
			_pending_touch_index = -1
			_pending_device = mb.device
			_pending_press_pos = _raw_mouse_pos


func _on_joystick_pressed() -> void:
	if _restoring_joystick or _pending_kind == _TouchKind.NONE:
		_pending_kind = _TouchKind.NONE
		return
	_joystick_active = true
	_joystick_kind = _pending_kind
	_joystick_touch_index = _pending_touch_index
	_joystick_device = _pending_device
	_joystick_press_pos = _pending_press_pos
	_joystick_current_pos = _pending_press_pos
	_pending_kind = _TouchKind.NONE


func _input(event: InputEvent) -> void:
	if _restoring_joystick:
		return
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.pressed:
			_raw_touch_positions[touch.index] = touch.position
		else:
			_raw_touch_positions.erase(touch.index)
			if _joystick_active and _joystick_kind == _TouchKind.SCREEN_TOUCH \
					and touch.index == _joystick_touch_index:
				_clear_joystick_state()
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		_raw_touch_positions[drag.index] = drag.position
		if _joystick_active and _joystick_kind == _TouchKind.SCREEN_TOUCH \
				and drag.index == _joystick_touch_index:
			_joystick_current_pos = drag.position
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_raw_mouse_pos = mb.position
			elif _joystick_active and (_joystick_kind == _TouchKind.MOUSE_BUTTON \
					or _joystick_device == InputEvent.DEVICE_ID_EMULATION):
				_clear_joystick_state()
	elif event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event
		_raw_mouse_pos = motion.position
		if _joystick_active and _joystick_kind == _TouchKind.MOUSE_BUTTON:
			_joystick_current_pos = motion.position


func _restore_joystick_touch(joystick: VirtualJoystick) -> void:
	if SceneTransition.is_transitioning():
		while SceneTransition.is_transitioning():
			await get_tree().process_frame
	if not _joystick_active or not GameManager.mobile_mode_active or get_tree().paused:
		return
	if not is_instance_valid(joystick) or not joystick.is_inside_tree():
		return
	if not OS.has_feature("mobile") \
			and (_joystick_kind == _TouchKind.MOUSE_BUTTON \
			or _joystick_device == InputEvent.DEVICE_ID_EMULATION) \
			and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_clear_joystick_state()
		return
	if not joystick.is_visible_in_tree():
		return

	var root: Window = get_tree().root
	var kind: _TouchKind = _joystick_kind
	var touch_index: int = _joystick_touch_index
	var device: int = _joystick_device
	var press_pos: Vector2 = _joystick_press_pos
	var target_pos: Vector2 = _joystick_current_pos

	_restoring_joystick = true
	if kind == _TouchKind.SCREEN_TOUCH:
		var touch_down := InputEventScreenTouch.new()
		touch_down.index = touch_index
		touch_down.pressed = true
		touch_down.position = press_pos
		touch_down.device = device
		root.push_input(touch_down, true)

		var drag := InputEventScreenDrag.new()
		drag.index = touch_index
		drag.position = target_pos
		drag.relative = target_pos - press_pos
		drag.device = device
		root.push_input(drag, true)
	elif kind == _TouchKind.MOUSE_BUTTON:
		var mouse_down := InputEventMouseButton.new()
		mouse_down.button_index = MOUSE_BUTTON_LEFT
		mouse_down.button_mask = MOUSE_BUTTON_MASK_LEFT
		mouse_down.pressed = true
		mouse_down.position = press_pos
		mouse_down.global_position = press_pos
		mouse_down.device = device
		root.push_input(mouse_down, true)

		var motion := InputEventMouseMotion.new()
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		motion.position = target_pos
		motion.global_position = target_pos
		motion.relative = target_pos - press_pos
		motion.device = device
		root.push_input(motion, true)
	_restoring_joystick = false


func _on_scene_changed() -> void:
	var scene: Node = get_tree().current_scene
	if scene != null and not scene.is_in_group(CursorManager.GAMEPLAY_GROUP):
		_clear_joystick_state()


func _on_pause_changed(is_paused: bool) -> void:
	if is_paused:
		_clear_joystick_state()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_raw_touch_positions.clear()
		_clear_joystick_state()


func _clear_joystick_state() -> void:
	_pending_kind = _TouchKind.NONE
	_joystick_active = false
	_joystick_kind = _TouchKind.NONE
	_joystick_touch_index = -1
