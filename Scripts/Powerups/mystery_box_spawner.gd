extends "res://Scripts/Powerups/powerup_spawner_base.gd"
## Spawns the unlabeled Supply Crate (Mystery Box) in an arena on a ramping chance,
## like ScannerSpawner: rare right after a drop, more likely as time passes.
## Never keeps more than 1 uncollected crate on the field and pauses rolling while a
## roulette is spinning.

@export var pickup_scene: PackedScene
@export var roulette_scene: PackedScene
@export var spawn_locator: PathFollow2D

@export var check_interval: float = 1.5
@export_range(0.0, 1.0) var start_chance: float = 0.02
@export_range(0.0, 1.0) var max_chance: float = 0.25
@export var ramp_time: float = 35.0
## Brief initial grace period before the first crate can roll.
@export var initial_delay: float = 8.0

var _since_drop: float = 0.0
var _until_roll: float = 0.0
var _pickup: Node = null


func _ready() -> void:
	max_active_pickups = 1
	add_to_group("powerup_spawners")
	_until_roll = initial_delay


## Called through the powerup_spawners group when the arena is won.
func stop() -> void:
	set_process(false)


func _process(delta: float) -> void:
	if is_instance_valid(_pickup) \
			or not get_tree().get_nodes_in_group("mystery_box_active").is_empty():
		_since_drop = 0.0
		return
	if not can_spawn_pickup():
		return
	_since_drop += delta
	_until_roll -= delta
	if _until_roll > 0.0:
		return
	_until_roll = check_interval
	if randf() < get_chance():
		_spawn()


func get_chance() -> float:
	return lerpf(start_chance, max_chance, clampf(_since_drop / maxf(ramp_time, 0.01), 0.0, 1.0))


func _spawn() -> void:
	if pickup_scene == null or spawn_locator == null or not can_spawn_pickup():
		return
	_since_drop = 0.0
	spawn_locator.progress_ratio = randf()
	var pickup_instance: Node2D = pickup_scene.instantiate() as Node2D
	if pickup_instance == null:
		return
	if roulette_scene != null:
		pickup_instance.set("roulette_scene", roulette_scene)
	add_child(pickup_instance)
	pickup_instance.global_position = spawn_locator.global_position
	_pickup = pickup_instance
	register_pickup(pickup_instance)
