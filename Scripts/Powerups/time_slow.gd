extends Node2D
## Power-up logic: Slows down time and turns screen grayscale.

@export var slow_duration: float = 3.0
@export var slow_factor: float = 0.4

func _ready() -> void:
	add_to_group("time_slow_effect")
	Engine.time_scale = slow_factor
	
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
	
	# Wait for duration (ignoring time_scale)
	await get_tree().create_timer(slow_duration, false, false, true).timeout
	
	Engine.time_scale = 1.0
	if OS.has_feature("web") or GameManager.force_web_mode:
		AudioServer.playback_speed_scale = 1.0
	else:
		var master_bus = AudioServer.get_bus_index("Master")
		var pitch_idx = _get_or_add_pitch_effect(master_bus)
		if pitch_idx != -1:
			AudioServer.get_bus_effect(master_bus, pitch_idx).pitch_scale = 1.0
			AudioServer.set_bus_effect_enabled(master_bus, pitch_idx, false)
	
	# Scene gone or being reloaded (a death during the slow): time and pitch are back to
	# normal above, and out of the tree get_tree() would be null
	if not is_instance_valid(main_scene) or not is_inside_tree():
		queue_free()
		return
		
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

func _get_or_add_pitch_effect(bus_idx: int) -> int:
	for i in range(AudioServer.get_bus_effect_count(bus_idx)):
		if AudioServer.get_bus_effect(bus_idx, i) is AudioEffectPitchShift:
			return i
	var effect = AudioEffectPitchShift.new()
	AudioServer.add_bus_effect(bus_idx, effect)
	return AudioServer.get_bus_effect_count(bus_idx) - 1
