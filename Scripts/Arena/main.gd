extends Node2D

const MOBILE_LIT_ARENA_TEXTURES: Dictionary = {
	0: "res://Assets/Sprites/gauntletdefinitivo5_lit.png",
	1: "res://Assets/Sprites/arena2_lit.png",
	2: "res://Assets/Sprites/arena3_lit.png",
}
const MOBILE_ENEMY_LASER_IMPACT_SCENE_PATH: String = "res://Scenes/Particles/enemy_laser_impact.tscn"
static var _mobile_enemy_laser_impact_scene: PackedScene

@onready var player = $PlayerInstance
@onready var crt_material: ShaderMaterial = $UILayer/ColorRect.material
@onready var glitch_sound: AudioStreamPlayer2D = $GlitchSound
@onready var cam: Camera2D = $Camera2D
@onready var saw_spawner: SawSpawner = $SawSpawner
@onready var saw_sound: AudioStreamPlayer2D = $SawSound
@onready var laser_wall_animated: AnimatedSprite2D = $LaserWallAnimation
@onready var drone_sprite: AnimatedSprite2D = get_node_or_null("DronePath/PathFollow2D/DroneSprite")
@onready var drone2_sprite: AnimatedSprite2D = get_node_or_null("DronePath2/PathFollow2D/DroneSprite")
@onready var fade_rect: ColorRect = $UILayer/FadeRect
@onready var main_light: PointLight2D = $MainLight2D
@onready var skull_icon: Sprite2D = $PauseMenu/skullIcon
@onready var skull_icon_label: Label = $PauseMenu/skullIcon/Label

var base_zoom: Vector2
@export var laser_explosion_particles: PackedScene
@export var enemy_laser_explosion: PackedScene
@export var asteroids_explosion_particles: PackedScene
@export var arena_index: int = 0

# Called when the node enters the scene tree for the first time.
func _enter_tree() -> void:
	# The mouse cursor hides while playing (CursorManager)
	add_to_group(CursorManager.GAMEPLAY_GROUP)
	GameManager.current_arena_index = arena_index
	_place_arcade_start()

## Arcade (and the phases after a boss): if the arena has an "ArcadePlayerStart" marker, the
## player (and the camera) start there instead of at the scene's position. Arena 3: the boss
## fight starts low, away from the boss, but with phases that is right on the enemies' spawn
## path, so they start in the middle. Done in _enter_tree, before the children's _ready: the
## first wave (PhaseManager) already keeps its spawns away from the player's position.
func _place_arcade_start() -> void:
	if not (GameManager.arcade_mode_active or GameManager.post_boss_phases):
		return
	var start: Node2D = get_node_or_null("ArcadePlayerStart") as Node2D
	var player_node: Node2D = get_node_or_null("PlayerInstance") as Node2D
	if start == null or player_node == null:
		return
	player_node.position = start.position
	var camera: Node2D = get_node_or_null("Camera2D") as Node2D
	if camera:
		camera.position = start.position

func _ready() -> void:
	if GameManager.mobile_mode_active and not GameManager.ios_version:
		_apply_mobile_baked_lighting()
	elif is_instance_valid(main_light):
		main_light.show()
	# Update deaths counter label in pause menu
	if is_instance_valid(skull_icon_label):
		skull_icon_label.text = str(GameManager.deaths_count)
		
	#reset shader parameters after a glitch global animation
	reset_shader_parameters()
	
	GameManager.can_pause = true
	# Arena clear timer for time achievements. A run only starts from phase 1 (no debug
	# jumps, no reloads after the arena is won) and keeps running across death reloads.
	# Arcade runs never clear the arena, so they don't count.
	if GameManager.phase_to_start <= 1 and not GameManager.arcade_mode_active:
		AchievementManager.begin_arena_run(arena_index)
	# Arena tracker: reaching an arena in the main mode unlocks it in arcade mode (see
	# ArcadeManager). Not from an arcade run, nor when this scene was run on its own from the
	# editor (no splash): only the real playthrough counts. Same for the "reached" achievements
	# (GameManager turns arena_2_reached into a visit to arena 2 at boot, for old saves).
	if GameManager.is_main_mode_playthrough():
		GameManager.mark_arena_visited(arena_index)
		# NEW GROUND: reaching arena 2 (normally after clearing arena 1)
		if arena_index == 1:
			AchievementManager.unlock(&"arena_2_reached")
		# FINAL FRONTIER: reaching arena 3 (ship 31)
		elif arena_index == 2:
			AchievementManager.unlock(&"arena_3_reached")
	base_zoom = cam.zoom
	player.died.connect(_on_player_died) # Replace with function body.
	player.connect("dash", Callable(self, "_on_player_dashed"))
	saw_spawner.first_saw_spawner.connect(saw_sound.play, CONNECT_ONE_SHOT)
	laser_wall_animated.play()
	
	if GameManager.mobile_mode_active:
		for light in find_children("*", "PointLight2D", true, false):
			light.shadow_enabled = false
			
	if is_instance_valid(drone_sprite):
		drone_sprite.play()
	if is_instance_valid(drone2_sprite):
		drone2_sprite.play()
	
	if GameManager.is_shader_animation:
		GameManager.play_glitch_effect(crt_material)
		GameManager.is_shader_animation = false
		
	var web: bool = OS.has_feature("web") or GameManager.force_web_mode
	if (GameManager.mobile_mode_active or web) and not is_arena_won():
		var ambient = get_node_or_null("AmbientParticles")
		if ambient:
			if OS.has_feature("web") or GameManager.force_web_mode:
				# WebGL stutter workaround: force compilation invisibly
				ambient.modulate.a = 0.0 # 100% invisible to the user
				get_tree().create_timer(1.0).timeout.connect(func():
					if is_instance_valid(ambient):
						ambient.emitting = false
						ambient.modulate.a = 1.0
				)
			else:
				# Mobile: immediate disable to save GPU performance, mobile compiles faster later
				ambient.emitting = false
			
	if GameManager.is_glitch_sound:
		GameManager.play_glitch_sound(glitch_sound)
		GameManager.is_glitch_sound = false
		
	GameManager.unfreeze_frame()

## Swaps the arena background to its pre-lit mobile sprite (loaded on demand so desktop never
## keeps mobile textures in RAM) and frees MainLight2D along with its 5 child PointLight2D nodes.
func _apply_mobile_baked_lighting() -> void:
	var bg: Sprite2D = get_node_or_null("Sprite2D") as Sprite2D
	var lit_path: String = MOBILE_LIT_ARENA_TEXTURES.get(arena_index, "")
	if bg != null and not lit_path.is_empty():
		var lit_texture: Texture2D = ResourceLoader.load(lit_path, "Texture2D") as Texture2D
		if lit_texture != null:
			bg.texture = lit_texture
	if is_instance_valid(main_light):
		main_light.hide()
		main_light.queue_free()


## True once every phase is cleared, also after a reload (the arena stays grey). Arcade mode
## has no last phase. The time slow reads it too, so it doesn't hand the colour back.
func is_arena_won() -> bool:
	return GameManager.phase_to_start > 10 and not GameManager.arcade_mode_active

func reset_shader_parameters():
	Engine.time_scale = 1.0
	var bg = get_node_or_null("Sprite2D")
	if not is_arena_won():
		if bg and bg.material:
			bg.material.set_shader_parameter("grayscale_amount", 0.0)
		
	if OS.has_feature("web") or GameManager.force_web_mode:
		AudioServer.playback_speed_scale = 1.0
	else:
		var master_bus = AudioServer.get_bus_index("Master")
		for i in range(AudioServer.get_bus_effect_count(master_bus)):
			if AudioServer.get_bus_effect(master_bus, i) is AudioEffectPitchShift:
				AudioServer.get_bus_effect(master_bus, i).pitch_scale = 1.0
				AudioServer.set_bus_effect_enabled(master_bus, i, false)
			
	if is_instance_valid(crt_material):
		ShaderManager.update_crt_shader_quality(crt_material)

func _on_death_zone_area_entered(area: Area2D) -> void:
	if area.is_in_group("asteroides"):
		# Arenas 2 and 3 have death zones in plain sight (arena 3's bridge zone starts right
		# under the gate), so the asteroid explodes instead of vanishing
		if arena_index >= 1 and asteroids_explosion_particles:
			var ast_exp_instance = asteroids_explosion_particles.instantiate()
			ast_exp_instance.global_position = area.global_position
			call_deferred("add_child", ast_exp_instance)
			
		area.queue_free()

func _on_laser_zone_area_entered(area: Area2D) -> void:
	if area.is_in_group("lasers"):
		if laser_explosion_particles:
			var laser_exp_instance = laser_explosion_particles.instantiate()
			laser_exp_instance.global_position = area.global_position
			call_deferred("add_child", laser_exp_instance)
		
		area.queue_free()
	
	elif area.is_in_group("enemy_laser"):
		var impact_scene: PackedScene = enemy_laser_explosion
		# Mobile only: swap LaserZone enemy-laser impacts to the lightweight AnimatedSprite2D
		# spritesheet (player-laser vs enemy-laser collisions in laser.gd keep CPUParticles2D).
		if GameManager.mobile_mode_active or OS.has_feature("mobile"):
			if _mobile_enemy_laser_impact_scene == null:
				_mobile_enemy_laser_impact_scene = ResourceLoader.load(
						MOBILE_ENEMY_LASER_IMPACT_SCENE_PATH, "PackedScene") as PackedScene
			if _mobile_enemy_laser_impact_scene != null:
				impact_scene = _mobile_enemy_laser_impact_scene
		if impact_scene:
			var enemy_laser_exp_instance = impact_scene.instantiate()
			enemy_laser_exp_instance.global_position = area.global_position
			call_deferred("add_child", enemy_laser_exp_instance)

		EnemyLaserPool.release(area)
		
func _on_player_died() -> void:
	Engine.time_scale = 1.0
	# Arcade: a death ends the run and the reload starts again from phase 1
	if GameManager.arcade_mode_active:
		ArcadeManager.end_run()

	# Reset shader and audio pitch
	var bg = get_node_or_null("Sprite2D")
	if not is_arena_won():
		if bg and bg.material:
			bg.material.set_shader_parameter("grayscale_amount", 0.0)
		
	if OS.has_feature("web") or GameManager.force_web_mode:
		AudioServer.playback_speed_scale = 1.0
	else:
		var master_bus = AudioServer.get_bus_index("Master")
		for i in range(AudioServer.get_bus_effect_count(master_bus)):
			if AudioServer.get_bus_effect(master_bus, i) is AudioEffectPitchShift:
				AudioServer.get_bus_effect(master_bus, i).pitch_scale = 1.0
				AudioServer.set_bus_effect_enabled(master_bus, i, false)
	# Reset modules for entities
	for g in ["asteroides", "enemigos", "enemy_laser", "saws"]:
		for node in get_tree().get_nodes_in_group(g):
			if is_instance_valid(node) and node is CanvasItem:
				node.modulate = Color.WHITE
		
	GameManager.can_pause = false
	GameManager.play_glitch_sound(glitch_sound)
	GameManager.stop_scoring()
	
	var glitch_tween = GameManager.play_glitch_effect(crt_material)
	# The glitch tween and the timer belong to GameManager / the SceneTree, so they finish
	# even if this scene left the tree meanwhile (another scene change got there first):
	# then get_tree() is null and there is nothing left to reload
	await glitch_tween.finished
	if not is_inside_tree():
		return
	await get_tree().create_timer(0.01).timeout
	if not is_inside_tree():
		return

	GameManager.reset_score()
	await GameManager.freeze_frame()
	if not is_inside_tree():
		GameManager.unfreeze_frame()
		return
	get_tree().call_deferred("reload_current_scene")
	
func fade_to_scene(target_scene_path: PackedScene, duration: float = 1.5):
	fade_rect.modulate.a = 0.0
	fade_rect.visible = true
	var tween = create_tween()
	tween.tween_property(fade_rect, "modulate:a", 1.0, duration)
	await tween.finished
	
	if target_scene_path:
		SceneTransition.change_scene_to_packed(target_scene_path)
