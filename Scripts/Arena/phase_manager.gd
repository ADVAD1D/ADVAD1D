# ==========================================
# PHASE MANAGER
# ==========================================
# This script handles the progression logic of the arenas.
# It controls the timer, the score requirements, and orchestrates
# the difficulty scaling for enemy spawners (Ships, Saws, Asteroids)
# based on the current phase. It also manages visual transitions 
# and UI updates between phases.
extends Node

const ARCADE_SKILL_MENU_SCRIPT: GDScript = preload("res://Scripts/UI/arcade_skill_menu.gd")
const BREAK_TIME_SCALE_SOURCE: StringName = &"arcade_phase_break"
const BREAK_TICK_SOUND: AudioStream = preload("res://Assets/Audio/344297__musiclegends__blip_select46.wav")

signal phase_started(phase_number, score_requirement)
signal phase_cleared(phase_number)
signal timer_updated(time_left_string)

@export var player_node: CharacterBody2D
@export var asteroid_node: Marker2D

@export var ship_enemy_spawner: Node2D
@export var saw_enemy_spawner: Node2D
## Arena 2's wall guns (LaserGunSpawner); how many per phase comes from "laser_guns".
@export var laser_gun_spawner: Node2D
## Arcade arena 3's small GEMELA (MiniBossSpawner); how many per phase comes from "mini_boss".
@export var mini_boss_spawner: Node2D

@export_group("Boss")
## Boss arena: in the main mode this boss comes before the phases (no timer, no score goal);
## beating it starts the phases (see post_boss_countdown). Arcade mode ignores it and plays
## the phases as usual.
@export var boss_scene: PackedScene
## Where the boss appears (and wanders around).
@export var boss_spawn: Node2D
## Seconds of the countdown shown after the boss is beaten; then the arena reloads as normal
## phases (GameManager.post_boss_phases), and clearing them wins it. 0 = beating the boss
## wins the arena right away.
@export var post_boss_countdown: float = 5.0
## Style of that countdown (like the tutorials' countdown).
@export var countdown_settings: LabelSettings
## Stat added when the boss is beaten (main mode), e.g. for an achievement.
@export var boss_defeated_stat: StringName = &""
@export_group("")

@export var phase_cooldown_timer: float = 1.0 # = 1.0
## Seconds to fade out the arena music when all phases are completed.
@export var music_fade_out_duration: float = 2.0

@export var wall_to_remove: StaticBody2D
@export var sprite_to_remove: AnimatedSprite2D
## Also freed when the last phase is won, with wall_to_remove (e.g. the LaserZone shape
## that covers the same opening, so lasers fly through it once it is open).
@export var nodes_to_remove: Array[Node] = []

@export_group("Arcade")
## Arcade mode only: past the last table phase, difficulty progress keeps growing this
## much per phase (1.0 = the last table phase), so enemies get more numerous and faster.
@export var arcade_overdrive_per_phase: float = 0.05
## Cap for that growth (1.0 = Phase 10, the last table phase; enemy speed, fire rate
## and saw speed peak at phase 10 so later Arcade phases stay fair).
@export var arcade_max_progress: float = 1.0
## From this phase on the number of enemy ships stops growing (more ships every phase
## becomes unplayable). Speed and fire rate keep scaling.
@export var arcade_ship_count_cap_phase: int = 8
## Arcade mode only: open the roguelike skill upgrade menu every N cleared phases (0 disables).
@export var arcade_skill_menu_interval: int = 5
## Arcade mode only: real seconds of slow-mo B&W rest between phases (skipped on skill menu phases).
@export var arcade_phase_break_duration: float = 3.0
## Engine.time_scale during the Arcade between-phase rest.
@export var arcade_phase_break_time_scale: float = 0.4
@export_group("")

@export_group("Phase glitch")
## At every new phase (not the first of a scene load) bands of the background slide
## sideways and its colours split for a moment, a light version of arena 4's bursts
## (Shaders/phase_glitch.gdshaderinc, in main_grayscale.gdshader). PC only: never with
## mobile_mode_active or on web. Arena 4's room runs its own (glitch_arena.gd turns this off).
@export var phase_glitch_enabled: bool = true
## Strength at the start (0-1); it fades to 0 over the duration.
@export var phase_glitch_strength: float = 1.0
@export var phase_glitch_duration: float = 0.5
## New random bands this often (seconds), so it stutters instead of holding still.
@export var phase_glitch_reseed_time: float = 0.05
@export_group("")

## The phase glitch's tween, and its last band set (a new burst_seed when it changes).
var _phase_glitch_tween: Tween
var _phase_glitch_step: int = -1
## False until the first phase of this scene load has started (that one is quiet).
var _phase_glitch_armed: bool = false

@onready var browser_support: bool = GameManager.browser_support
@onready var relative_control_active: bool = GameManager.relative_control_active

@onready var background_sprite: Sprite2D = $"../Sprite2D"
@onready var time_progress_bar: TextureProgressBar = $"../UILayer/HUD".get_node("TimeBarContainer/TimeProgressBar")
@onready var time_bar_container: HBoxContainer = $"../UILayer/HUD".get_node("TimeBarContainer")
@onready var phase_label: Label = $"../UILayer/HUD".get_node("PhaseLabel")
## True while the phase label shows "PHASE: n" (not "ARENA WIN"), so a language switch
## rewrites it.
var _phase_label_shows_phase: bool = false
@onready var objective_label: Label = $"../UILayer/HUD".get_node("ObjectiveLabel")
@onready var code_label: Label = $"../UILayer/HUD".get_node("CodeLabel")

@onready var success_sound: AudioStreamPlayer2D = $"../SucessSound"
@onready var asteroids_spawner: Marker2D = $"../AsteroidSpawner"

var arena_enemy_configs = {
	#0: { "min_shoot": 0.5, 
		#"max_shoot": 0.8, 
		#"min_ship": 2.0, 
		#"max_ship": 5.0, 
		#"max_saw": 2.0, 
		#"min_ship_spd": 250.0, 
		#"max_ship_spd": 500.0, 
		#"sep_radius": 75.0, 
		#"sep_strength": 100.0, 
		#"can_retreat": true, 
		#"fire_range": 1500.0 },
		
	0: { "min_shoot": 0.5,
		"max_shoot": 0.8,
		"min_ship": 2.0, 
		"max_ship": 3.0, 
		"max_saw": 2.0, 
		"min_ship_spd": 250.0, 
		"max_ship_spd": 500.0, 
		"sep_radius": 75.0, 
		"sep_strength": 100.0, 
		"can_retreat": true, 
		"fire_range": 1500.0 },
		
		
#writw new timeouts values (no change)
	1: { "min_shoot": 0.4, #0.4
		"max_shoot": 0.6, #0.6
		"min_ship": 5.0, #5.0
		"max_ship": 6.0, #6.0
		"max_saw": 3.0, #3.0
		"min_ship_spd": 400.0, 
		"max_ship_spd": 500.0, 
		"sep_radius": 300.0, 
		"sep_strength": 300.0,
		"can_retreat": false,
		"fire_range": 3500.0,
		# Laser guns on the walls: {from phase: how many}
		"laser_guns": {3: 1, 5: 2, 7: 3, 10: 4} },
		
	2: { "min_shoot": 0.3, 
		"max_shoot": 0.5, 
		"min_ship": 2.0, 
		"max_ship": 3.0, 
		"max_saw": 4.0, 
		"min_ship_spd": 300.0, 
		"max_ship_spd": 600.0, 
		"sep_radius": 150.0, 
		"sep_strength": 300.0, 
		"can_retreat": true, 
		"fire_range": 2000.0,
		# Arcade and the phases after the boss (the main mode starts with the boss fight):
		# small GEMELAs {from phase: how many}
		"mini_boss": {1: 1, 6: 2} },

	# Arena 4 (glitch hexagon): everything at once, the simulation breaking apart
	3: { "min_shoot": 0.3,
		"max_shoot": 0.55,
		"min_ship": 3.0,
		"max_ship": 5.0,
		"max_saw": 3.0,
		"min_ship_spd": 350.0,
		"max_ship_spd": 600.0,
		"sep_radius": 200.0,
		"sep_strength": 300.0,
		"can_retreat": true,
		"fire_range": 2500.0,
		# Laser guns on the hexagon's two vertical walls: {from phase: how many}
		"laser_guns": {3: 1, 6: 2, 9: 3},
		# Small GEMELAs: {from phase: how many}
		"mini_boss": {5: 1, 8: 2} }
}

var arena_phase_requirements = {
	0: { 
		1: 500, 
		2: 1000, 
		3: 1500, 
		4: 2000, 
		5: 2500, 
		6: 3000, 
		7: 3500, 
		8: 4000, 
		9: 4500, 
		10: 5000 },
	
	1: { 
		1: 1000, 
		2: 2000, 
		3: 3000, 
		4: 4000, 
		5: 5000, 
		6: 6000, 
		7: 7000, 
		8: 8000, 
		9: 9000, 
		10: 10000 },
	
	2: { 
		1: 1500, 
		2: 2500, 
		3: 3500, 
		4: 4500, 
		5: 5500, 
		6: 6500, 
		7: 7500, 
		8: 8500, 
		9: 9500,
		10: 10500 },

	3: {
		1: 2000,
		2: 3000,
		3: 4000,
		4: 5000,
		5: 6000,
		6: 7000,
		7: 8000,
		8: 9000,
		9: 10000,
		10: 11000 }
}

var arena_phase_durations = {
	0: { 
		1: 10.0, 
		2: 15.0, 
		3: 20.0, 
		4: 30.0, 
		5: 40.0, 
		6: 50.0, 
		7: 60.0, 
		8: 70.0, 
		9: 80.0, 
		10: 100.0 },
		
	1: { 
		1: 15.0, 
		2: 20.0, 
		3: 25.0, 
		4: 35.0, 
		5: 45.0, 
		6: 55.0, 
		7: 65.0, 
		8: 75.0, 
		9: 85.0, 
		10: 105.0 },
		
	2: { 
		1: 25.0, 
		2: 30.0, 
		3: 40.0, 
		4: 50.0, 
		5: 60.0, 
		6: 70.0, 
		7: 80.0, 
		8: 90.0, 
		9: 100.0,
		10: 110.0 },

	3: {
		1: 25.0,
		2: 30.0,
		3: 40.0,
		4: 50.0,
		5: 60.0,
		6: 70.0,
		7: 80.0,
		8: 90.0,
		9: 100.0,
		10: 115.0 }
}

var current_phase: int = 0
var phase_timer: float
var current_score_requirement: int
var is_phase_active: bool = false
var last_time_string: String = ""
var last_seconds_int: int = -1
var restart_from_phase: bool = true
var _countdown_timer: Timer
var _countdown_label: Label
var _break_active: bool = false
var _break_time_left: float = 0.0
var _break_overlay: Control
var _break_number_label: Label
var _break_bar_fill: ColorRect
var _break_bar_width: float = 88.0
var _break_last_sec: int = -1
var _break_tick_player: AudioStreamPlayer

func _ready() -> void:
	GameManager.score_updated.connect(_on_score_updated)
	# The pause menu's EN/ES switch: "PHASE: n" is built in code, so rewrite it
	GameManager.language_changed.connect(_update_phase_label.unbind(1))

	# Phases shown in the debug menu are now handled directly by the debug menu script.
	# Arcade runs have no end, so they don't use the speedrun timer
	if GameManager.speedrun_mode_active and not GameManager.arcade_mode_active:
		GameManager.start_speedrun()
	_log_message("Phase manager ready to execute")
	_log_message("Speedrun timer started!")
	# The background's material outlives a reload (a sub-resource of the cached scene), so
	# a phase glitch cut short by a death or a quit must not come back with the arena
	if is_instance_valid(background_sprite) and background_sprite.material is ShaderMaterial:
		background_sprite.material.set_shader_parameter("burst", 0.0)
	code_label.modulate.a = 0.0
	#ready in current phase
	if  restart_from_phase == true:
		current_phase = GameManager.phase_to_start - 1

	if _is_boss_fight():
		_start_boss_fight()
	else:
		start_new_phase()

	time_progress_bar.max_value = phase_timer

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	if GameManager.show_debug_menu:
		if is_instance_valid(background_sprite) and background_sprite.material != null:
			DebugMenu.track("Arena Grayscale", "%.2f" % background_sprite.material.get_shader_parameter("grayscale_amount"))

	if is_instance_valid(_countdown_label) and is_instance_valid(_countdown_timer):
		_countdown_label.text = "%0.1f" % _countdown_timer.time_left

	if _break_active:
		_update_arcade_phase_break(delta)

	if not is_phase_active:
		return
		
	phase_timer = phase_timer - delta
	
	if is_instance_valid(time_progress_bar):
		time_progress_bar.value = phase_timer
	
	# OPTIMIZATION: Solo generar el texto del timer visual si los segundos enteros cambiaron.
	# Esto NO afecta a la precisión de la jugabilidad, ya que phase_timer se sigue
	# calculando con precisión de milisegundos para determinar el cambio de fase.
	var current_sec = int(phase_timer)
	if current_sec != last_seconds_int:
		last_seconds_int = current_sec
		@warning_ignore("integer_division")
		var minutes = current_sec / 60
		var seconds = current_sec % 60
		var new_time_string = "%02d:%02d" % [minutes, seconds]
		if new_time_string != last_time_string:
			last_time_string = new_time_string
			timer_updated.emit(new_time_string)
	
	if phase_timer <= 0:
		# The player's death is already reloading the scene (main.gd): a second reload from
		# here would pull the scene out from under that death sequence
		if is_instance_valid(player_node) and player_node.get("player_died"):
			return
		_on_phase_failure()
		
## "PHASE: n" in the current language (Localization/es.po).
func _update_phase_label() -> void:
	if _phase_label_shows_phase and is_instance_valid(phase_label):
		phase_label.text = tr("PHASE: ") + str(current_phase)


## Initializes the next phase, checks if the arena has been completed, and sets up the
## timer and requirements.
func start_new_phase():
	current_phase = current_phase + 1

	#yes, i don't use elifs
	if not _has_phase(current_phase):
		_win_arena()
		return

	_log_message(["--- Starting Phase ---", current_phase])
	GameManager.reset_score()

	_phase_label_shows_phase = true
	_update_phase_label()

	var current_phase_duration = _get_phase_duration(current_phase)

	phase_timer = current_phase_duration

	if is_instance_valid(time_progress_bar):
		time_progress_bar.max_value = current_phase_duration
		time_progress_bar.value = current_phase_duration

	current_score_requirement = _get_phase_requirement(current_phase)
	if GameManager.arcade_mode_active:
		ArcadeManager.on_phase_started(current_phase)
	phase_started.emit(current_phase, current_score_requirement)
	# The first phase of a scene load is quiet; every new phase glitches the background
	if _phase_glitch_armed:
		_play_phase_glitch()
	_phase_glitch_armed = true
	# Arcade roguelike draft & checkpoint: opens ONCE when first reaching Phase 5, 10, 15...
	# (before enemies spawn and before the phase timer starts). Dying later respawns at this
	# phase WITHOUT re-opening the menu; the player must reach the next multiple of 5 to upgrade.
	if GameManager.arcade_mode_active and arcade_skill_menu_interval > 0 \
			and current_phase > 0 and current_phase % arcade_skill_menu_interval == 0 \
			and ArcadeManager.can_open_skill_menu_for_phase(current_phase):
		ArcadeManager.claim_checkpoint_phase(current_phase)
		await _open_arcade_skill_menu()
		if not is_inside_tree() or (is_instance_valid(player_node) and player_node.get("player_died")):
			return
	apply_difficulty()
	is_phase_active = true


## The phase glitch on the background (see the "Phase glitch" exports): a tween fades the
## shader's burst from phase_glitch_strength to 0, with new bands every reseed time.
func _play_phase_glitch() -> void:
	if not phase_glitch_enabled or not is_inside_tree():
		return
	if GameManager.mobile_mode_active or OS.has_feature("web") or GameManager.force_web_mode:
		return
	if not (is_instance_valid(background_sprite) and background_sprite.material is ShaderMaterial):
		return
	if _phase_glitch_tween:
		_phase_glitch_tween.kill()
	_phase_glitch_step = -1
	_phase_glitch_tween = create_tween()
	_phase_glitch_tween.tween_method(_set_phase_glitch, 1.0, 0.0, phase_glitch_duration)


## left: 1 when the glitch starts, 0 when it's over.
func _set_phase_glitch(left: float) -> void:
	if not is_instance_valid(background_sprite):
		return
	var mat: ShaderMaterial = background_sprite.material as ShaderMaterial
	if mat == null:
		return
	mat.set_shader_parameter("burst", phase_glitch_strength * left)
	var step: int = int((1.0 - left) * phase_glitch_duration / maxf(phase_glitch_reseed_time, 0.01))
	if step != _phase_glitch_step:
		_phase_glitch_step = step
		mat.set_shader_parameter("burst_seed", randf() * 1000.0)

## Every phase cleared (or the boss beaten): the arena turns grey, the spawners stop and the
## way out opens.
func _win_arena() -> void:
	_log_message("You win all phases!")
	_phase_label_shows_phase = false
	phase_label.text = "ARENA WIN"
	phase_label.visible = true  # hidden during a boss fight
	gray_scale_transition()
	fade_out_time_bar()
	MusicPlayer.fade_out_and_stop(music_fade_out_duration)
	if GameManager.is_speedrun_running:
		GameManager.stop_speedrun()
	AchievementManager.complete_arena_run(GameManager.current_arena_index)

	if GameManager.mobile_mode_active or OS.has_feature("web") or GameManager.force_web_mode:
		var ambient = get_node_or_null("../AmbientParticles")
		if ambient:
			ambient.emitting = true
			
	var codelabel_tween = create_tween()
	
	# (object, property, final value, duration)
	if GameManager.current_arena_index == 1:
		code_label.text = ">ZGVhdGhhcmVuYQ=="
		codelabel_tween.tween_property(code_label, "modulate:a", 1.0, 1.0)
	elif GameManager.current_arena_index == 2:
		code_label.text = "bWFpbmFyZW5h"
		codelabel_tween.tween_property(code_label, "modulate:a", 1.0, 1.0)
	else:
		codelabel_tween.tween_property(code_label, "modulate:a", 1.0, 1.0)
	
	if is_instance_valid(objective_label):
		fade_out_objective_label()
	
	if is_instance_valid(saw_enemy_spawner):
		saw_enemy_spawner.stop()
		
	if is_instance_valid(ship_enemy_spawner):
		ship_enemy_spawner.stop()

	if is_instance_valid(laser_gun_spawner):
		laser_gun_spawner.stop()

	if is_instance_valid(mini_boss_spawner):
		mini_boss_spawner.stop()

	call_deferred("_stop_powerup_spawners")
		
	if is_instance_valid(wall_to_remove):
		wall_to_remove.queue_free()
	for node in nodes_to_remove:
		if is_instance_valid(node):
			node.queue_free()
		
	if is_instance_valid(sprite_to_remove):
		start_fade_out_sprite(sprite_to_remove)
		
	if is_instance_valid(asteroids_spawner):
		asteroids_spawner.stop()

# --- Boss arena ---------------------------------------------------------------------

## Arcade and the phases after the boss (post_boss_phases) skip the boss fight.
func _is_boss_fight() -> bool:
	return boss_scene != null and not GameManager.arcade_mode_active \
			and not GameManager.post_boss_phases

## Main mode of a boss arena: no phase timer or score goal, only the boss. A death reloads
## the scene and the fight starts over (phase_to_start stays 1). Once it is beaten the
## arena reloads as phases (post_boss_countdown > 0), or phase_to_start goes past the last
## table phase so a reload keeps the arena won. Asteroids and powerups keep coming as usual.
func _start_boss_fight() -> void:
	if GameManager.phase_to_start > _last_table_phase():
		_win_arena()
		return
	current_phase = 1
	var boss = boss_scene.instantiate()
	if is_instance_valid(boss_spawn):
		boss.position = boss_spawn.global_position
	boss.defeated.connect(_on_boss_defeated)
	get_parent().call_deferred("add_child", boss)
	# The boss's health bar (with its name) takes the labels' place at the top
	if is_instance_valid(phase_label):
		phase_label.visible = false
	if is_instance_valid(objective_label):
		objective_label.visible = false
	if is_instance_valid(time_bar_container):
		time_bar_container.visible = false

func _on_boss_defeated() -> void:
	success_sound.play()
	if boss_defeated_stat != &"":
		AchievementManager.add_stat(boss_defeated_stat)
	if post_boss_countdown <= 0.0:
		GameManager.phase_to_start = _last_table_phase() + 1
		_win_arena()
		return
	_start_post_boss_countdown()

## After the boss: a countdown, then the scene reloads as normal phases from phase 1. The
## state is set right away, so a death during the countdown also reloads into the phases.
## No new asteroids meanwhile.
func _start_post_boss_countdown() -> void:
	GameManager.post_boss_phases = true
	GameManager.phase_to_start = 1
	if is_instance_valid(asteroids_spawner):
		asteroids_spawner.stop()

	_countdown_timer = Timer.new()
	_countdown_timer.one_shot = true
	_countdown_timer.wait_time = post_boss_countdown
	_countdown_timer.timeout.connect(_on_post_boss_countdown_finished)
	add_child(_countdown_timer)
	_countdown_timer.start()

	# Centre of the screen (the bottom has the HUD's own timer); anchored so it stays
	# centred when a phone widens the viewport
	_countdown_label = Label.new()
	_countdown_label.label_settings = countdown_settings
	_countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_countdown_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_countdown_label.anchor_left = 0.5
	_countdown_label.anchor_right = 0.5
	_countdown_label.anchor_top = 0.5
	_countdown_label.anchor_bottom = 0.5
	_countdown_label.offset_left = -84.0
	_countdown_label.offset_right = 84.0
	_countdown_label.offset_top = -24.0
	_countdown_label.offset_bottom = 24.0
	_countdown_label.pivot_offset = Vector2(84.0, 24.0)
	_countdown_label.scale = Vector2(0.6135, 0.6135)
	_countdown_label.text = "%0.1f" % post_boss_countdown
	var ui_layer: Node = get_node_or_null("../UILayer")
	if ui_layer:
		ui_layer.add_child(_countdown_label)
		# Under the CRT overlay, like the HUD
		ui_layer.move_child(_countdown_label, 1)

func _on_post_boss_countdown_finished() -> void:
	# A player dying right now is already reloading the scene (into the phases)
	if is_instance_valid(player_node) and player_node.get("player_died"):
		return
	_log_message("Boss beaten: the arena restarts as phases")
	GameManager.is_shader_animation = true
	GameManager.is_glitch_sound = true
	get_tree().call_deferred("reload_current_scene")

func _on_score_updated(new_score: int):
	_log_message(["Score Update: ", new_score])
	# GameManager is an autoload: its signal still reaches this node while the scene is being
	# reloaded, when it's out of the tree (get_tree() null)
	if not is_inside_tree():
		return
	# Arcade: a dead player can't clear the phase, the death already ended the run (restart
	# from phase 1). The main mode lets a laser still flying after the death clear it.
	if GameManager.arcade_mode_active and is_instance_valid(player_node) \
			and player_node.get("player_died"):
		return
	if is_phase_active and new_score >= current_score_requirement:
		_on_phase_success()
		
## Called when the player reaches the required score for the current phase.
## Clears the enemies and triggers the next phase sequence.
func _on_phase_success():
	is_phase_active = false
	_log_message(["fase", current_phase, "completada"])
	success_sound.play()
	phase_cleared.emit(current_phase)
	if GameManager.arcade_mode_active:
		ArcadeManager.on_phase_cleared(current_phase)
	await clear_the_board()
	var next_phase: int = current_phase + 1
	GameManager.phase_to_start = next_phase
	# Arcade breather (opt-in in Settings, OFF by default): 3s slow-mo B&W rest between phases,
	# skipped when the next phase opens the skill upgrade menu (which already serves as the breather).
	if GameManager.arcade_mode_active and GameManager.arcade_phase_break_enabled \
			and arcade_phase_break_duration > 0.0 \
			and not _will_open_skill_menu(next_phase):
		await _run_arcade_phase_break(next_phase)
		if not is_inside_tree() or (is_instance_valid(player_node) and player_node.get("player_died")):
			return
	start_new_phase()


func _exit_tree() -> void:
	if _break_active:
		_break_active = false
		GameManager.release_time_scale(BREAK_TIME_SCALE_SOURCE)
		if is_instance_valid(MusicPlayer):
			MusicPlayer.set_phase_break_slow_mode(false)


## True if entering `phase` will open the Arcade roguelike skill menu.
func _will_open_skill_menu(phase: int) -> bool:
	if not GameManager.arcade_mode_active or arcade_skill_menu_interval <= 0:
		return false
	if phase <= 0 or phase % arcade_skill_menu_interval != 0:
		return false
	if not ArcadeManager.can_open_skill_menu_for_phase(phase):
		return false
	var scene: Node = get_tree().current_scene
	return ArcadeManager.has_upgradable_skills_in_scene(scene)


## Gives the player a 5-second slow-motion black-and-white breather between Arcade phases
## with a live 5.0 -> 0.0 countdown inside UILayer (under the CRT shader).
func _run_arcade_phase_break(next_phase: int) -> void:
	if not is_inside_tree() or not GameManager.arcade_mode_active:
		return
	if is_instance_valid(player_node) and player_node.get("player_died"):
		return

	# Halt enemy spawners so no enemy spawns during the rest window.
	_pause_enemy_spawners_for_break()

	_break_active = true
	_break_time_left = arcade_phase_break_duration
	_break_last_sec = int(ceilf(_break_time_left)) + 1

	GameManager.request_time_scale(BREAK_TIME_SCALE_SOURCE, arcade_phase_break_time_scale)
	MusicPlayer.set_phase_break_slow_mode(true)
	_set_break_grayscale(true)
	_show_break_overlay(next_phase)

	while _break_active and _break_time_left > 0.0:
		if not is_inside_tree() or not GameManager.arcade_mode_active:
			break
		if is_instance_valid(player_node) and player_node.get("player_died"):
			break
		await get_tree().process_frame

	_break_active = false
	GameManager.release_time_scale(BREAK_TIME_SCALE_SOURCE)
	MusicPlayer.set_phase_break_slow_mode(false)

	var alive: bool = is_inside_tree() and not (is_instance_valid(player_node)
			and player_node.get("player_died"))
	if alive:
		_set_break_grayscale(false)
		_hide_break_overlay(true)
	else:
		_hide_break_overlay(false)


func _update_arcade_phase_break(delta: float) -> void:
	# Convert scaled delta back to real seconds so the 5.0s countdown is accurate under slow-mo
	# while still pausing naturally when the player opens the Pause Menu.
	var real_dt: float = clampf(delta / maxf(Engine.time_scale, 0.05), 0.0, 0.1)
	_break_time_left = maxf(_break_time_left - real_dt, 0.0)

	if is_instance_valid(_break_number_label):
		_break_number_label.text = "%.1f" % _break_time_left

	if is_instance_valid(_break_bar_fill):
		var ratio: float = clampf(_break_time_left / maxf(arcade_phase_break_duration, 0.01), 0.0, 1.0)
		_break_bar_fill.size.x = roundf(_break_bar_width * ratio)

	var whole_sec: int = ceili(_break_time_left)
	if whole_sec >= 1 and whole_sec < _break_last_sec:
		_break_last_sec = whole_sec
		if whole_sec <= 3 and is_instance_valid(_break_tick_player):
			_break_tick_player.pitch_scale = 0.85 + float(3 - whole_sec) * 0.15
			_break_tick_player.play()
		if is_instance_valid(_break_number_label):
			_break_number_label.pivot_offset = _break_number_label.size * 0.5
			_break_number_label.scale = Vector2(1.22, 1.22)
			var pop: Tween = _break_number_label.create_tween().set_ignore_time_scale(true)
			pop.tween_property(_break_number_label, "scale", Vector2.ONE, 0.18) \
					.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _pause_enemy_spawners_for_break() -> void:
	if is_instance_valid(ship_enemy_spawner):
		ship_enemy_spawner.configure_for_phase(0, {})
	if is_instance_valid(saw_enemy_spawner):
		saw_enemy_spawner.configure_for_phase(0, {})
	if is_instance_valid(laser_gun_spawner):
		laser_gun_spawner.configure_for_phase(0, {})
	if is_instance_valid(mini_boss_spawner):
		mini_boss_spawner.configure_for_phase(0, {})


func _set_break_grayscale(enable: bool) -> void:
	if not is_inside_tree():
		return
	# Never strip grayscale if TimeWarp is actively owning the B&W look.
	if not enable and GameManager.has_time_scale_request(&"time_warp"):
		return
	var target_gray: float = 1.0 if enable else 0.0
	var target_mod: Color = Color(0.28, 0.28, 0.28) if enable else Color.WHITE
	var tween: Tween = create_tween().set_ignore_time_scale(true)
	tween.set_parallel(true)
	if is_instance_valid(background_sprite) and background_sprite.material is ShaderMaterial:
		tween.tween_property(background_sprite.material, "shader_parameter/grayscale_amount",
				target_gray, 0.35)
	for group_name in ["asteroides", "enemigos", "enemy_laser", "saws"]:
		for node in get_tree().get_nodes_in_group(group_name):
			if is_instance_valid(node) and node is CanvasItem:
				tween.tween_property(node, "modulate", target_mod, 0.35)


func _show_break_overlay(next_phase: int) -> void:
	_hide_break_overlay(false)
	var scene: Node = get_tree().current_scene
	var ui_layer: Node = scene.get_node_or_null("UILayer") if scene != null else null
	if ui_layer == null:
		return

	var overlay: Control = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ui_layer.add_child(overlay)
	var crt_rect: Node = ui_layer.get_node_or_null("ColorRect")
	if crt_rect != null:
		ui_layer.move_child(overlay, crt_rect.get_index())

	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	overlay.position = Vector2.ZERO
	overlay.size = vp_size

	var center: CenterContainer = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.position = Vector2.ZERO
	center.size = vp_size
	overlay.add_child(center)

	var box: VBoxContainer = VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 2)
	center.add_child(box)

	var sub_lbl: Label = Label.new()
	sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lbl.text = tr("PHASE %d INCOMING") % next_phase
	var sub_settings: LabelSettings = FontManager.pixel_label_settings(14)
	sub_settings.font_color = Color(0.08, 0.08, 0.08, 1.0)
	sub_settings.outline_color = Color(0.85, 0.96, 1.0, 1.0)
	sub_settings.shadow_color = Color(0.0, 0.0, 0.0, 0.85)
	sub_lbl.label_settings = sub_settings
	box.add_child(sub_lbl)

	var num_lbl: Label = Label.new()
	num_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	num_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	num_lbl.text = "%.1f" % _break_time_left
	var num_settings: LabelSettings = FontManager.pixel_label_settings(38)
	num_settings.font_color = Color(0.05, 0.05, 0.05, 1.0)
	num_settings.outline_size = 3
	num_settings.outline_color = Color(1.0, 1.0, 1.0, 1.0)
	num_settings.shadow_size = 4
	num_settings.shadow_color = Color(0.0, 0.0, 0.0, 0.9)
	num_lbl.label_settings = num_settings
	box.add_child(num_lbl)

	var bar_wrap: CenterContainer = CenterContainer.new()
	bar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(bar_wrap)

	var bar_bg: ColorRect = ColorRect.new()
	bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_bg.custom_minimum_size = Vector2(_break_bar_width, 3.0)
	bar_bg.color = Color(0.06, 0.06, 0.06, 0.85)
	bar_wrap.add_child(bar_bg)

	var bar_fill: ColorRect = ColorRect.new()
	bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_fill.position = Vector2.ZERO
	bar_fill.size = Vector2(_break_bar_width, 3.0)
	bar_fill.color = Color(0.95, 0.98, 1.0, 1.0)
	bar_bg.add_child(bar_fill)

	var tick_player: AudioStreamPlayer = AudioStreamPlayer.new()
	tick_player.stream = BREAK_TICK_SOUND
	tick_player.bus = &"SFX"
	tick_player.volume_db = -6.0
	overlay.add_child(tick_player)

	overlay.modulate.a = 0.0
	var fade_in: Tween = overlay.create_tween().set_ignore_time_scale(true)
	fade_in.tween_property(overlay, "modulate:a", 1.0, 0.22) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	_break_overlay = overlay
	_break_number_label = num_lbl
	_break_bar_fill = bar_fill
	_break_tick_player = tick_player


func _hide_break_overlay(animate: bool) -> void:
	if not is_instance_valid(_break_overlay):
		_break_overlay = null
		_break_number_label = null
		_break_bar_fill = null
		_break_tick_player = null
		return
	var target: Control = _break_overlay
	_break_overlay = null
	_break_number_label = null
	_break_bar_fill = null
	_break_tick_player = null
	if animate and target.is_inside_tree():
		var fade_out: Tween = target.create_tween().set_ignore_time_scale(true)
		fade_out.tween_property(target, "modulate:a", 0.0, 0.18)
		fade_out.tween_callback(target.queue_free)
	else:
		target.queue_free()


## Pauses gameplay at the start of every 5th Arcade phase (5, 10, 15...) and opens the
## roguelike 3-choice skill menu INSIDE UILayer (underneath the CRT shader).
func _open_arcade_skill_menu() -> void:
	await get_tree().create_timer(0.18, false, false, true).timeout
	if not is_inside_tree() or not GameManager.arcade_mode_active:
		return
	if is_instance_valid(player_node) and player_node.get("player_died"):
		return
	# If the player opened the pause menu during the brief beat, wait until they close it.
	while is_inside_tree() and get_tree().paused:
		await get_tree().process_frame
	if not is_inside_tree() or not GameManager.arcade_mode_active:
		return
	if is_instance_valid(player_node) and player_node.get("player_died"):
		return

	var scene: Node = get_tree().current_scene
	if not ArcadeManager.has_upgradable_skills_in_scene(scene):
		return

	var prev_can_pause: bool = GameManager.can_pause
	GameManager.can_pause = false
	get_tree().paused = true
	MusicPlayer.set_skill_menu_slow_mode(true)

	var offered: Array[Dictionary] = ArcadeManager.pick_random_skills_for_scene(scene, 3)
	var menu: Control = ARCADE_SKILL_MENU_SCRIPT.new()
	menu.setup(current_phase, offered)

	# Mount inside UILayer right BEFORE ColorRect so the CRT / scanlines shader renders over it.
	var ui_layer: Node = scene.get_node_or_null("UILayer") if scene != null else null
	if ui_layer != null:
		ui_layer.add_child(menu)
		var crt_rect: Node = ui_layer.get_node_or_null("ColorRect")
		if crt_rect != null:
			ui_layer.move_child(menu, crt_rect.get_index())
	elif scene != null:
		scene.add_child(menu)
	else:
		add_child(menu)

	await menu.closed

	MusicPlayer.set_skill_menu_slow_mode(false)
	if is_inside_tree():
		get_tree().paused = false
	GameManager.can_pause = prev_can_pause
		
## Called when the timer runs out before reaching the required score.
## Kills the player, triggers a screen glitch, and restarts the current phase.
func _on_phase_failure():
	is_phase_active = false
	_log_message("NO TIME LEFT. Restart Scene.")
	GameManager.stop_scoring()
	
	if is_instance_valid(player_node):
		player_node.vanish()
	
	clear_the_board()
	
	GameManager.is_shader_animation = true
	GameManager.is_glitch_sound = true
	GameManager.phase_to_start = current_phase
	# Arcade: running out of time ends the run, the reload starts again from phase 1
	if GameManager.arcade_mode_active:
		ArcadeManager.end_run()

	get_tree().call_deferred("reload_current_scene")
	
## Immediately kills all active enemies on the screen.
## Note: The enemies handle their own staggered explosions via die_silently() 
## to prevent mobile performance drops.
func clear_the_board():
	_log_message("Limpiando el tablero")
			
	get_tree().call_group("saws", "die_silently")
	get_tree().call_group("enemies", "die_silently")
	
## Phase table lookups. Past the last phase of the tables (only reachable in arcade
## mode) the values are extrapolated from the end of the tables.
func _get_requirements_table() -> Dictionary:
	var arena: int = GameManager.current_arena_index
	return arena_phase_requirements.get(arena, arena_phase_requirements[0])

func _get_durations_table() -> Dictionary:
	return arena_phase_durations.get(GameManager.current_arena_index, arena_phase_durations[0])

func _last_table_phase() -> int:
	return int(_get_requirements_table().keys().max())

## In arcade mode every phase exists; in the main mode the table ends the arena.
func _has_phase(phase: int) -> bool:
	return _get_requirements_table().has(phase) or GameManager.arcade_mode_active

## Score goal. Past the table it keeps the step between the last two phases
## (arena 1: 5000, 5500, 6000...).
func _get_phase_requirement(phase: int) -> int:
	var reqs: Dictionary = _get_requirements_table()
	if reqs.has(phase):
		return int(reqs[phase])
	var last: int = _last_table_phase()
	var step: int = int(reqs[last]) - int(reqs.get(last - 1, 0))
	return int(reqs[last]) + (phase - last) * step

## Phase length. Past the table it keeps the points-per-second pace of the last phase,
## so later phases last longer without getting easier (arena 1: 100s, 110s, 120s...).
func _get_phase_duration(phase: int) -> float:
	var dur: Dictionary = _get_durations_table()
	if dur.has(phase):
		return float(dur[phase])
	if not GameManager.arcade_mode_active:
		return 60.0
	var last: int = _last_table_phase()
	var pace: float = float(_get_phase_requirement(last)) / float(dur.get(last, 60.0))
	return roundf(_get_phase_requirement(phase) / pace)

## 0 at phase 1, 1 at the last table phase. In arcade mode it keeps growing past 1
## (lerp extrapolates: more ships, faster, shooting more often) up to arcade_max_progress.
func _get_difficulty_progress(phase: int) -> float:
	var last: int = _last_table_phase()
	if phase > last and GameManager.arcade_mode_active:
		return minf(1.0 + (phase - last) * arcade_overdrive_per_phase, arcade_max_progress)
	return float(phase - 1) / maxf(last - 1.0, 1.0)

func apply_difficulty():
	var progress = _get_difficulty_progress(current_phase)

	var config = arena_enemy_configs.get(GameManager.current_arena_index, arena_enemy_configs[0])
	var cur_min_shoot = config["min_shoot"]
	var cur_max_shoot = config["max_shoot"]
	var cur_min_ship = config["min_ship"]
	var cur_max_ship = config["max_ship"]
	var cur_max_saw = config["max_saw"]

	# Arena 2 mobile performance tuning: fewer ships and slower minimum fire rate.
	# PC keeps the table values (min_shoot = 0.4, max_ship = 6.0) completely untouched.
	if GameManager.current_arena_index == 1 \
			and (GameManager.mobile_mode_active or OS.has_feature("mobile")):
		cur_max_shoot = 0.8
		cur_min_shoot = 0.6
		cur_max_ship = 3.0
		cur_min_ship = minf(cur_min_ship, cur_max_ship)
	
	if relative_control_active:
		cur_max_shoot = 0.9
		cur_min_shoot = 0.6
		cur_max_ship = 4.0
		cur_min_ship = minf(cur_min_ship, cur_max_ship)
	
	var cur_min_ship_spd = config.get("min_ship_spd", 250.0)
	var cur_max_ship_spd = config.get("max_ship_spd", 500.0)
	var cur_sep_radius = config.get("sep_radius", 75.0)
	var cur_sep_strength = config.get("sep_strength", 100.0)
	var cur_can_retreat = config.get("can_retreat", true)
	var cur_fire_range = config.get("fire_range", 1500.0)
	
	# ==========================================
	# SHIPS DIFFICULTY & PARAMETER INSTANTIATION
	# ==========================================
	_log_message(["Apply difficult from Phase:", current_phase, "Progress: ", progress])
	
	# Calculate the maximum number of enemy ships for the current phase using linear interpolation (lerp).
	# This scales the number of enemies smoothly from 'cur_min_ship' (at phase 1) to 'cur_max_ship' (at the last phase).
	# Arcade: past arcade_ship_count_cap_phase the count stays at that phase's value
	var ship_count_progress = progress
	if GameManager.arcade_mode_active and current_phase > arcade_ship_count_cap_phase:
		ship_count_progress = _get_difficulty_progress(arcade_ship_count_cap_phase)
	var ship_max_enemies = int(lerp(cur_min_ship, cur_max_ship, ship_count_progress))
	
	# Pack all the calculated properties into a dictionary. This acts as a configuration blueprint 
	# that will be sent to the spawner. Using lerp() allows stats like speed and fire rate to 
	# become progressively harder as the player advances through the phases.
	var ship_config = {
		"speed": lerp(cur_min_ship_spd, cur_max_ship_spd, progress),
		"shoot_timerate": lerp(cur_max_shoot, cur_min_shoot, progress), # Note: max_shoot is used first because a lower timer value means faster shooting
		"separation_radius": cur_sep_radius,
		"separation_strength": cur_sep_strength,
		"can_retreat": cur_can_retreat,
		"fire_range": cur_fire_range
	}
	
	# If the spawner node exists in the scene, we inject the calculated parameters into it.
	# The spawner will then read this dictionary and assign these properties to every new ship it instantiates.
	if is_instance_valid(ship_enemy_spawner):
		ship_enemy_spawner.configure_for_phase(ship_max_enemies, ship_config)
		
	#saws difficulty
	var saw_max_enemies = int(cur_max_saw)
	var saw_config = {"speed": lerp(700.0, 1200.0, progress)}
	
	if is_instance_valid(saw_enemy_spawner):
		saw_enemy_spawner.configure_for_phase(saw_max_enemies, saw_config)

	# Laser guns (arena 2): count from the "laser_guns" table, shooting more often later on
	if is_instance_valid(laser_gun_spawner):
		var gun_config = {"cooldown_scale": lerp(1.0, 0.7, minf(progress, 1.0))}
		laser_gun_spawner.configure_for_phase(_get_phase_count(config, "laser_guns"), gun_config)

	# Small GEMELA (arcade arena 3): count from the "mini_boss" table, attacking more often later
	if is_instance_valid(mini_boss_spawner):
		var mini_config = {"cooldown_scale": lerp(1.0, 0.7, minf(progress, 1.0))}
		mini_boss_spawner.configure_for_phase(_get_phase_count(config, "mini_boss"), mini_config)

## How many of something the current phase gets from a {from phase: count} table of the
## arena config ("laser_guns", "mini_boss"): the value of the highest "from phase" reached.
func _get_phase_count(config: Dictionary, key: String) -> int:
	var table: Dictionary = config.get(key, {})
	var best_phase: int = 0
	var count: int = 0
	for from_phase in table:
		if current_phase >= int(from_phase) and int(from_phase) > best_phase:
			best_phase = int(from_phase)
			count = int(table[from_phase])
	return count

## Smoothly fades out and deletes a target sprite (e.g., arena background elements).
func start_fade_out_sprite(target_sprite: AnimatedSprite2D):
	var tween = create_tween()
	tween.tween_property(target_sprite, "modulate:a", 0.0, 1.0)
	tween.tween_callback(target_sprite.queue_free)
	
## Changes the objective label to a victory message and fades it out smoothly.
func fade_out_objective_label():
	
	#browsers can't show some characters, for this reason change win text in this version
	if browser_support == true:
		objective_label.text = "CONGRATULATIONS!"
	elif GameManager.current_arena_index == 1:
		objective_label.text = "bWVudGFs" #base64 encrypted text easter egg
	else:
		objective_label.text = "> (ツ)"
		
	_log_message("iniciando fade out de los labels")
	var tween = create_tween()
	if is_instance_valid(objective_label):
		tween.tween_property(objective_label, "modulate:a", 0.0, 1.0)
		tween.tween_callback(objective_label.queue_free)
		
## Animates the background shader into grayscale when the player completes all phases.
func gray_scale_transition():
	var tween = create_tween()
	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_IN_OUT)
	
	tween.tween_property(
		background_sprite.material,
		"shader_parameter/grayscale_amount",
		1.0,
		2.0
	)
	
## Smoothly fades out the HUD time bar when the arena is completed.
func fade_out_time_bar():
	var tween = create_tween()
	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_IN_OUT)
	
	tween.tween_property(time_bar_container, "modulate:a", 0.0, 1.0)
		
func _log_message(message):
	if GameManager.is_debug_text == true:
		var final_string = ""
		if typeof(message) == TYPE_ARRAY:
			for arg in message:
				final_string += str(arg) + " "
			final_string = final_string.strip_edges()
		else:
			final_string = str(message)
		print_rich("[color=yellow][DEV LOG][/color] " + final_string)
	else:
		return

#stop powerup spawners in finish all phases to avoid entities memory leaks
func _stop_powerup_spawners():
	get_tree().call_group("powerup_spawners", "stop")
