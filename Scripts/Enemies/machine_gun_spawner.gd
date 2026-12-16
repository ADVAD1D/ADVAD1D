extends Node2D
## Arena 3 probabilistic spawner for MachineGunEnemy. Connects to PhaseNode.phase_started so it
## only runs during Arena 3 phases (post-boss & arcade) and never during the GEMELA boss fight.
## Periodically rolls a ramping spawn chance and sends a hunter ship for a short active window,
## followed by a cooldown once the ship is destroyed or retreats via portal.

@export var enemy_scene: PackedScene
@export var portal_scene: PackedScene
@export var player_node: CharacterBody2D
@export var spawn_locator_node: PathFollow2D
@export var safe_spawn_radius: float = 550.0
@export var max_active: int = 1

@export_group("Probability")
## Seconds between spawn probability rolls while ready.
@export var check_interval: float = 2.0
## Chance per roll right after the cooldown ends...
@export_range(0.0, 1.0) var start_chance: float = 0.15
## ...ramping up to this chance after ramp_time seconds.
@export_range(0.0, 1.0) var max_chance: float = 0.45
@export var ramp_time: float = 20.0
## Brief delay at the start of a phase before rolling.
@export var initial_delay: float = 4.0
## Cooldown (seconds) after the ship dies or retreats before rolling again.
@export var cooldown_after_exit: float = 7.0

@export_group("Active Window")
## Short duration range (seconds) the ship stays active before retreating through a portal.
@export var min_active_duration: float = 9.0
@export var max_active_duration: float = 13.0

var is_active: bool = false

var _phase_node: Node
var _ship_spawner: Node
var _alive: int = 0
var _generation: int = 0
var _cooldown_left: float = 0.0
var _since_ready: float = 0.0
var _until_roll: float = 0.0


func _ready() -> void:
	set_process(false)
	_phase_node = get_node_or_null("../PhaseNode")
	_ship_spawner = get_node_or_null("../EnemySpawner")
	if _phase_node != null and _phase_node.has_signal("phase_started"):
		_phase_node.phase_started.connect(_on_phase_started)
		# PhaseNode sits earlier in arena3.tscn, so phase 1 may already be active by _ready().
		if _phase_node.get("is_phase_active"):
			_on_phase_started(int(_phase_node.get("current_phase")), 0)


func _on_phase_started(_phase_number: int, _score_requirement: int) -> void:
	_generation += 1
	_alive = 0
	get_tree().call_group("machine_gun_enemies", "die_silently")
	_cooldown_left = initial_delay
	_since_ready = 0.0
	_until_roll = check_interval
	is_active = true
	set_process(true)


func stop() -> void:
	is_active = false
	set_process(false)


func _process(delta: float) -> void:
	if not is_active:
		return
	if not _is_phase_running():
		stop()
		return
	if _alive >= max_active:
		return
	if _cooldown_left > 0.0:
		_cooldown_left -= delta
		return
	_since_ready += delta
	_until_roll -= delta
	if _until_roll > 0.0:
		return
	_until_roll = check_interval
	if randf() < _get_spawn_chance():
		_try_spawn()


func _is_phase_running() -> bool:
	if is_instance_valid(_ship_spawner) and not _ship_spawner.get("is_active"):
		return false
	if is_instance_valid(_phase_node) and not _phase_node.get("is_phase_active"):
		return false
	return true


func _get_spawn_chance() -> float:
	var weight: float = clampf(_since_ready / maxf(ramp_time, 0.01), 0.0, 1.0)
	return lerpf(start_chance, max_chance, weight)


func _get_phase_config() -> Dictionary:
	if is_instance_valid(_ship_spawner):
		var cfg = _ship_spawner.get("enemy_current_config")
		if cfg is Dictionary:
			return cfg.duplicate()
	return {}


func _try_spawn() -> void:
	if not is_inside_tree() or enemy_scene == null or spawn_locator_node == null \
			or not is_instance_valid(player_node) or _alive >= max_active:
		return

	var config: Dictionary = _get_phase_config()
	var spawn_position: Vector2 = _pick_spawn_position(config)
	if spawn_position == Vector2.INF:
		return

	if portal_scene != null:
		var portal_instance: Node2D = portal_scene.instantiate()
		call_deferred("add_child", portal_instance)
		portal_instance.set_deferred("global_position", spawn_position)

	var enemy_instance: Node2D = enemy_scene.instantiate()
	enemy_instance.add_to_group("enemies")
	enemy_instance.add_to_group("machine_gun_enemies")

	config["active_duration"] = randf_range(min_active_duration, max_active_duration)
	if enemy_instance.has_method("setup"):
		enemy_instance.setup(config)

	enemy_instance.died.connect(_on_enemy_finished.bind(_generation))
	_alive += 1
	_since_ready = 0.0
	call_deferred("add_child", enemy_instance)
	enemy_instance.global_position = spawn_position


func _pick_spawn_position(config: Dictionary) -> Vector2:
	var cur_sep_radius: float = float(config.get("separation_radius", 150.0))
	var existing_enemies: Array[Node] = get_tree().get_nodes_in_group("enemies")
	for i in 12:
		spawn_locator_node.progress_ratio = randf()
		var candidate: Vector2 = spawn_locator_node.global_position
		if candidate.distance_to(player_node.global_position) <= safe_spawn_radius:
			continue
		var too_close: bool = false
		for enemy in existing_enemies:
			if is_instance_valid(enemy) and not enemy.is_queued_for_deletion() \
					and not enemy.is_in_group("laser_guns"):
				if candidate.distance_to(enemy.global_position) < cur_sep_radius * 1.5:
					too_close = true
					break
		if not too_close:
			return candidate
	return Vector2.INF


func _on_enemy_finished(_enemy_ref: Node, generation: int) -> void:
	if generation != _generation:
		return
	_alive = maxi(_alive - 1, 0)
	_cooldown_left = cooldown_after_exit
	_since_ready = 0.0
	_until_roll = check_interval
