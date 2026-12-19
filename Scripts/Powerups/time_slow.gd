extends Node2D
## Power-up logic: Slows down time and turns screen grayscale.

@export var slow_duration: float = 3.0
@export var slow_factor: float = 0.4

@export_group("Camera zoom")
## How much closer the camera gets while time is slow (1.0 = none, 1.12 = 12 % closer).
@export var zoom_factor: float = 1.12
## Real seconds the camera takes to close in (fast at first, landing softly).
@export var zoom_in_time: float = 0.8
## Real seconds it takes to go back when the slow ends (soft start and soft landing).
@export var zoom_out_time: float = 0.9

const TIME_SCALE_SOURCE: StringName = &"time_warp"

var _camera: Camera2D
var _camera_base_zoom: Vector2
var _zoom_tween: Tween
var _slow_active: bool = false

func _ready() -> void:
	add_to_group("time_slow_effect")
	_slow_active = true
	GameManager.request_time_scale(TIME_SCALE_SOURCE, slow_factor)
	_zoom_camera(true)

	# Pitch logic
	if OS.has_feature("web") or GameManager.force_web_mode:
		AudioServer.playback_speed_scale = slow_factor
	else:
		var master_bus = AudioServer.get_bus_index("Master")
		var pitch_idx = _get_or_add_pitch_effect(master_bus)
		if pitch_idx != -1:
			AudioServer.set_bus_effect_enabled(master_bus, pitch_idx, true)
			AudioServer.get_bus_effect(master_bus, pitch_idx).pitch_scale = slow_factor
	
	var main_scene = get_tree().current_scene
	var tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	
	# Grayscale background
	if main_scene:
		var bg = main_scene.get_node_or_null("Sprite2D")
		if bg and bg.material:
			tween.tween_property(bg.material, "shader_parameter/grayscale_amount", 1.0, 0.5)
			
	# Darken enemies and asteroids to simulate B&W without melting mobile GPUs
	var groups_to_darken = ["asteroides", "enemigos", "enemy_laser", "saws"]
	for g in groups_to_darken:
		for node in get_tree().get_nodes_in_group(g):
			if node is CanvasItem:
				tween.parallel().tween_property(node, "modulate", Color(0.2, 0.2, 0.2), 0.5)
	
	# Wait for duration (ignoring time_scale), including any Arcade roguelike bonus.
	var effective_duration: float = slow_duration + ArcadeManager.get_timewarp_bonus_duration()
	await get_tree().create_timer(effective_duration, false, false, true).timeout
	
	_release_slow_effect()
	
	# Scene gone or being reloaded (a death during the slow): time and pitch are back to
	# normal above, and out of the tree get_tree() would be null
	if not is_instance_valid(main_scene) or not is_inside_tree():
		queue_free()
		return

	_zoom_camera(false)

	var revert_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	# Always one step, so the tween runs and finishes even with nothing to hand back (a tween
	# without steps never emits finished and this node would stay)
	revert_tween.tween_interval(0.5)
	var bg = main_scene.get_node_or_null("Sprite2D")
	# A won arena stays grey (PhaseManager's own transition, still running if it was won during
	# the slow): handing the colour back would fight it, colour the arena and snap it to grey
	var arena_won: bool = main_scene.has_method("is_arena_won") and main_scene.is_arena_won()
	if bg and bg.material and not arena_won:
		revert_tween.parallel().tween_property(bg.material, "shader_parameter/grayscale_amount",
				0.0, 0.5)
		
	for g in groups_to_darken:
		for node in get_tree().get_nodes_in_group(g):
			if is_instance_valid(node) and node is CanvasItem:
				revert_tween.parallel().tween_property(node, "modulate", Color.WHITE, 0.5)
				
	await revert_tween.finished
	queue_free()


func _exit_tree() -> void:
	_release_slow_effect()


func _release_slow_effect() -> void:
	if not _slow_active:
		return
	_slow_active = false
	GameManager.release_time_scale(TIME_SCALE_SOURCE)
	if OS.has_feature("web") or GameManager.force_web_mode:
		AudioServer.playback_speed_scale = 1.0
	else:
		var master_bus = AudioServer.get_bus_index("Master")
		var pitch_idx = _get_or_add_pitch_effect(master_bus)
		if pitch_idx != -1:
			AudioServer.get_bus_effect(master_bus, pitch_idx).pitch_scale = 1.0
			AudioServer.set_bus_effect_enabled(master_bus, pitch_idx, false)

## Closes the camera in (on) or takes it back to the zoom it had (off). The tween belongs to
## the camera, not to this node, which frees itself before the zoom-out ends; it ignores
## Engine.time_scale (the slow itself, the scanner) and stops with the pause menu.
func _zoom_camera(closer: bool) -> void:
	if closer:
		_camera = get_viewport().get_camera_2d()
		if _camera == null:
			return
		_camera_base_zoom = _camera.zoom
	elif not is_instance_valid(_camera) or not _camera.is_inside_tree():
		return
	if _zoom_tween and _zoom_tween.is_valid():
		_zoom_tween.kill()
	_zoom_tween = _camera.create_tween().set_ignore_time_scale(true)
	if closer:
		_zoom_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_zoom_tween.tween_property(_camera, "zoom", _camera_base_zoom * zoom_factor,
				zoom_in_time)
	else:
		_zoom_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_zoom_tween.tween_property(_camera, "zoom", _camera_base_zoom, zoom_out_time)

func _get_or_add_pitch_effect(bus_idx: int) -> int:
	for i in range(AudioServer.get_bus_effect_count(bus_idx)):
		if AudioServer.get_bus_effect(bus_idx, i) is AudioEffectPitchShift:
			return i
	var effect = AudioEffectPitchShift.new()
	AudioServer.add_bus_effect(bus_idx, effect)
	return AudioServer.get_bus_effect_count(bus_idx) - 1
