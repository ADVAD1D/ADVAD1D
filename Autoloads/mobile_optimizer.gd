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

## Enemy/projectile lights enabled at the same time on mobile.
@export var enemy_light_budget: int = 6
## Their lit area on mobile (texture_scale multiplier; fewer pixels to light).
@export var enemy_light_scale: float = 0.7

var _enemy_lights: Array[PointLight2D] = []
var _budget_timer: float = 0.0


func _ready():
	# Detect if running on a mobile OS
	if OS.get_name() == "Android" or OS.get_name() == "iOS":
		# Automatically toggle the mobile controls on GameManager
		GameManager.mobile_mode_active = true

	apply_performance_settings()
	get_tree().node_added.connect(_on_node_added)


## Applies framerate and performance settings based on the current mobile mode
func apply_performance_settings():
	if GameManager.mobile_mode_active:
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

## Every node entering the tree (pooled lasers re-enter on each shot): enemy lights join
## the budget.
func _on_node_added(node: Node) -> void:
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
	if _enemy_lights.is_empty():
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
