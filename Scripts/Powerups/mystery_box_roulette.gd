class_name MysteryBoxRoulette
extends Node2D
## Slot-machine roulette triggered when the player collects a Supply Crate (Mystery Box).
## Cycles through a spritesheet of the powerups available in the current arena, slows down
## time while rolling (UNLESS TimeWarp is already active), lands on a weighted random
## powerup, and grants it to the player.

const ROULETTE_GROUP: StringName = &"mystery_box_active"
const SPIN_BLUR_FRAME: int = 6
## World-space offset above the player ship (camera zoom is 0.25 -> ~45 screen px above).
const FOLLOW_OFFSET: Vector2 = Vector2(0.0, -175.0)
## Base world scale of the 50x50 roulette icon (~47 screen px at 0.25 zoom).
const ICON_BASE_SCALE: Vector2 = Vector2(3.8, 3.8)
## Time scale during the roulette spin when TimeWarp is NOT active.
@export var roulette_time_scale: float = 0.25

## Weighted catalog of every arena powerup. Only entries whose spawner exists in the
## current arena enter the roulette pool.
const POWERUP_CATALOG: Array[Dictionary] = [
	{
		"id": &"ally_saw",
		"label": "ALLY SAW",
		"frame": 0,
		"scene_path": "res://Scenes/powerup1.tscn",
		"spawner_names": ["PowerUp1Spawner"],
		"attach_to_player": false,
		"active_group": &"",
		"weight": 26.0,
	},
	{
		"id": &"shield",
		"label": "LASER SHIELD",
		"frame": 1,
		"scene_path": "res://Scenes/laser_shield.tscn",
		"spawner_names": ["LaserShieldSpawner"],
		"attach_to_player": true,
		"active_group": &"player_shield",
		"weight": 24.0,
	},
	{
		"id": &"timewarp",
		"label": "TIMEWARP",
		"frame": 2,
		"scene_path": "res://Scenes/time_slow.tscn",
		"spawner_names": ["TimeSlowSpawner"],
		"attach_to_player": false,
		"active_group": &"time_slow_effect",
		"weight": 18.0,
	},
	{
		"id": &"quad_laser",
		"label": "QUAD LASER",
		"frame": 3,
		"scene_path": "res://Scenes/quad_laser.tscn",
		"spawner_names": ["QuadLaserSpawner"],
		"attach_to_player": true,
		"active_group": &"player_quad_laser",
		"weight": 15.0,
	},
	{
		"id": &"triple_shot",
		"label": "TRIPLE SHOT",
		"frame": 4,
		"scene_path": "res://Scenes/triple_shot.tscn",
		"spawner_names": ["TripleShotSpawner"],
		"attach_to_player": true,
		"active_group": &"player_triple_shot",
		"weight": 16.0,
	},
	{
		"id": &"scanner",
		"label": "SCANNER",
		"frame": 5,
		"scene_path": "res://Scenes/scanner.tscn",
		"spawner_names": ["ScannerSpawner"],
		"attach_to_player": true,
		"active_group": &"player_scanner",
		"weight": 11.0,
	},
]

## Decelerating step intervals (real seconds, ignoring Engine.time_scale) for gambling tension.
const STEP_DELAYS: Array[float] = [
	0.045, 0.045, 0.050, 0.055, 0.062, 0.072,
	0.085, 0.100, 0.120, 0.150, 0.190, 0.240,
]

var _player: Node2D = null
var _did_slow_time: bool = false
var _saved_time_scale: float = 1.0
var _applied_time_scale: float = 1.0
var _reward_granted: bool = false

@onready var reel_sprite: AnimatedSprite2D = $ReelSprite
@onready var result_label: Label = $ResultLabel
@onready var tick_sound: AudioStreamPlayer = $TickSound
@onready var win_sound: AudioStreamPlayer = $WinSound


func setup(player_node: Node2D) -> void:
	_player = player_node


func _ready() -> void:
	add_to_group(ROULETTE_GROUP)
	z_index = 60
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node2D
	if is_instance_valid(_player):
		global_position = _player.global_position + FOLLOW_OFFSET

	_setup_result_label()
	reel_sprite.animation = &"reel"
	reel_sprite.stop()
	reel_sprite.scale = Vector2.ZERO

	# Only slow down time if TimeWarp is NOT already active (and Scanner isn't slowing time).
	if not _is_timewarp_active() and not _is_scanner_slowing():
		_saved_time_scale = Engine.time_scale
		Engine.time_scale = minf(_saved_time_scale, roulette_time_scale)
		_applied_time_scale = Engine.time_scale
		_did_slow_time = true

	_run_roulette()


func _process(_delta: float) -> void:
	if is_instance_valid(_player) and not _player.get("player_died"):
		global_position = _player.global_position + FOLLOW_OFFSET


func _exit_tree() -> void:
	_restore_time_scale()


func _setup_result_label() -> void:
	var settings := LabelSettings.new()
	settings.font = FontManager.PIXEL_FONT
	settings.font_size = 24
	settings.font_color = Color(1.0, 0.98, 0.55)
	settings.outline_size = 3
	settings.outline_color = Color(0.0, 0.78, 1.0)
	settings.shadow_size = 3
	settings.shadow_color = Color(0.0, 0.14, 0.18, 0.9)
	result_label.label_settings = settings
	result_label.visible = false
	result_label.scale = Vector2(3.0, 3.0)


func _run_roulette() -> void:
	var arena_entries: Array[Dictionary] = _collect_arena_entries()
	if arena_entries.is_empty():
		_restore_time_scale()
		queue_free()
		return

	var winner: Dictionary = _pick_weighted_winner(arena_entries)
	var winner_idx: int = 0
	for i in arena_entries.size():
		if arena_entries[i]["id"] == winner["id"]:
			winner_idx = i
			break

	# Pop-in animation (real-time, pauses with game)
	var pop_in: Tween = create_tween().set_ignore_time_scale(true)
	pop_in.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	pop_in.tween_property(reel_sprite, "scale", ICON_BASE_SCALE * 1.15, 0.10) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop_in.tween_property(reel_sprite, "scale", ICON_BASE_SCALE, 0.08)

	# Calculate starting index so the final step lands squarely on `winner_idx`.
	var total_steps: int = STEP_DELAYS.size()
	var pool_size: int = arena_entries.size()
	var current_idx: int = posmod(winner_idx - (total_steps - 1), pool_size)

	for step in total_steps:
		if not is_inside_tree() or _is_player_dead():
			_restore_time_scale()
			queue_free()
			return

		var delay: float = STEP_DELAYS[step]
		var entry: Dictionary = arena_entries[current_idx]
		var is_last: bool = step == total_steps - 1

		# Flash the motion-blur reel frame briefly between fast ticks
		if step > 0 and delay < 0.09:
			reel_sprite.frame = SPIN_BLUR_FRAME
			await get_tree().create_timer(0.02, false, false, true).timeout
			if not is_inside_tree() or _is_player_dead():
				_restore_time_scale()
				queue_free()
				return

		reel_sprite.frame = int(entry["frame"])

		if is_last:
			break

		# Rising-pitch slot tick + micro punch
		var progress: float = float(step) / float(maxi(total_steps - 1, 1))
		tick_sound.pitch_scale = lerpf(0.75, 1.35, progress)
		tick_sound.play()
		reel_sprite.scale = ICON_BASE_SCALE * 1.12
		var settle: Tween = create_tween().set_ignore_time_scale(true)
		settle.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
		settle.tween_property(reel_sprite, "scale", ICON_BASE_SCALE, minf(delay * 0.7, 0.08))

		await get_tree().create_timer(delay, false, false, true).timeout
		current_idx = (current_idx + 1) % pool_size

	if not is_inside_tree() or _is_player_dead():
		_restore_time_scale()
		queue_free()
		return

	# JACKPOT LOCK-IN!
	_on_winner_locked(winner)


func _on_winner_locked(winner: Dictionary) -> void:
	win_sound.play()

	# Flash gold/white and elastic punch
	reel_sprite.modulate = Color(2.2, 2.0, 1.2)
	var punch: Tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	punch.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	punch.tween_property(reel_sprite, "scale", ICON_BASE_SCALE * 1.48, 0.10) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	punch.tween_property(reel_sprite, "modulate", Color.WHITE, 0.25)
	punch.chain().tween_property(reel_sprite, "scale", ICON_BASE_SCALE * 1.15, 0.14) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	result_label.text = tr(String(winner["label"])) + "!"
	result_label.visible = true
	result_label.modulate.a = 0.0
	var lbl_tween: Tween = create_tween().set_ignore_time_scale(true)
	lbl_tween.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	lbl_tween.tween_property(result_label, "modulate:a", 1.0, 0.10)

	# Restore time (unless TimeWarp was already active or the prize itself is TimeWarp),
	# then grant the winning powerup right away so combat flows seamlessly.
	var won_timewarp: bool = winner["id"] == &"timewarp"
	if won_timewarp:
		# TimeSlow takes ownership of Engine.time_scale (0.4 -> 1.0)
		_did_slow_time = false
	else:
		_restore_time_scale()

	_grant_powerup(winner)

	# Hold jackpot display briefly, then shrink out cleanly
	await get_tree().create_timer(0.45, false, false, true).timeout
	if not is_inside_tree():
		return

	var exit_tween: Tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	exit_tween.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	exit_tween.tween_property(reel_sprite, "scale", Vector2.ZERO, 0.18) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	exit_tween.tween_property(result_label, "modulate:a", 0.0, 0.15)
	await exit_tween.finished
	if is_inside_tree():
		queue_free()


func _grant_powerup(entry: Dictionary) -> void:
	if _reward_granted or not is_instance_valid(_player) or _player.get("player_died"):
		return
	_reward_granted = true

	var scene_path: String = String(entry["scene_path"])
	var packed: PackedScene = ResourceLoader.load(scene_path, "PackedScene") as PackedScene
	if packed == null:
		return
	var reward: Node = packed.instantiate()
	if bool(entry["attach_to_player"]):
		_player.add_child(reward)
		if reward is Node2D:
			(reward as Node2D).position = Vector2.ZERO
	else:
		var arena: Node = get_tree().current_scene
		if arena == null:
			arena = get_parent()
		if arena != null:
			arena.add_child(reward)
			if reward is Node2D:
				(reward as Node2D).global_position = _player.global_position


## Discovers which catalog powerups actually exist in the current arena by inspecting
## the arena's powerup spawners (so Arena 1 gets its 4, Arena 2 gets its 5, Arena 3/4 get 6).
func _collect_arena_entries() -> Array[Dictionary]:
	var available_paths: Dictionary = {}
	var scene: Node = get_tree().current_scene
	for spawner in get_tree().get_nodes_in_group("powerup_spawners"):
		var reward: Variant = spawner.get("reward_scene")
		if reward is PackedScene and not (reward as PackedScene).resource_path.is_empty():
			available_paths[(reward as PackedScene).resource_path] = true

	var entries: Array[Dictionary] = []
	for item in POWERUP_CATALOG:
		var path: String = String(item["scene_path"])
		var present: bool = available_paths.has(path)
		if not present and scene != null:
			for spawner_name in item["spawner_names"]:
				if scene.get_node_or_null(String(spawner_name)) != null:
					present = true
					break
		if present:
			entries.append(item)

	if entries.is_empty():
		entries.append(POWERUP_CATALOG[0])
	return entries


## Weighted probability roll among arena powerups that aren't already active on the player.
func _pick_weighted_winner(arena_entries: Array[Dictionary]) -> Dictionary:
	var eligible: Array[Dictionary] = []
	for item in arena_entries:
		if not _is_entry_active(item):
			eligible.append(item)
	# If every single arena powerup is somehow active at once, fall back to Ally Saw (stackable).
	if eligible.is_empty():
		return arena_entries[0]

	var total_weight: float = 0.0
	for item in eligible:
		total_weight += float(item["weight"])
	var roll: float = randf() * total_weight
	var acc: float = 0.0
	for item in eligible:
		acc += float(item["weight"])
		if roll <= acc:
			return item
	return eligible[eligible.size() - 1]


func _is_entry_active(entry: Dictionary) -> bool:
	var group: StringName = entry["active_group"]
	if group == &"":
		return false
	if group == &"time_slow_effect":
		return _is_timewarp_active()
	if not is_instance_valid(_player):
		return false
	for child in _player.get_children():
		if child.is_in_group(group):
			return true
	return false


func _is_timewarp_active() -> bool:
	return not get_tree().get_nodes_in_group("time_slow_effect").is_empty()


func _is_scanner_slowing() -> bool:
	if not is_instance_valid(_player):
		return false
	for child in _player.get_children():
		if child.is_in_group("player_scanner") and int(child.get("state")) == 1:
			return true
	return false


func _is_player_dead() -> bool:
	return not is_instance_valid(_player) or bool(_player.get("player_died"))


func _restore_time_scale() -> void:
	if not _did_slow_time:
		return
	_did_slow_time = false
	# Never overwrite TimeWarp if it became active meanwhile, or Scanner if currently scanning.
	if is_inside_tree() and (_is_timewarp_active() or _is_scanner_slowing()):
		return
	if is_equal_approx(Engine.time_scale, _applied_time_scale):
		Engine.time_scale = _saved_time_scale
	elif Engine.time_scale < 1.0:
		Engine.time_scale = 1.0
