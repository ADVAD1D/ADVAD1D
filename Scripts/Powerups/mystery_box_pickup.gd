extends Area2D
## Unlabeled supply crate pickup. On touch, shrinks away and opens MysteryBoxRoulette
## above the player so they discover the surprise roulette.

@export var roulette_scene: PackedScene
@export var bob_amplitude: float = 8.0
@export var bob_speed: float = 3.0

var base_y_position: float = 0.0
var spawn_time: float = 0.2
var _collected: bool = false
var _spawn_tween: Tween

@onready var sprite: Sprite2D = $Sprite2D


func _ready() -> void:
	scale = Vector2.ZERO
	_spawn_tween = create_tween()
	_spawn_tween.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	_spawn_tween.tween_property(self, "scale", Vector2(4.5, 4.5), spawn_time)


func _physics_process(_delta: float) -> void:
	if _collected:
		return
	for body in get_overlapping_bodies():
		if body.is_in_group("player") and not body.get("player_died"):
			# Wait if another crate roulette is already spinning.
			if not get_tree().get_nodes_in_group("mystery_box_active").is_empty():
				return
			_collected = true
			call_deferred("_open_roulette", body)
			break


func _process(_delta: float) -> void:
	var t: float = Time.get_ticks_msec() * 0.001
	sprite.position.y = base_y_position + sin(t * bob_speed) * bob_amplitude


func _open_roulette(player_node: Node2D) -> void:
	remove_from_group("powerup_pickups")
	if roulette_scene != null and is_instance_valid(player_node):
		var roulette: Node2D = roulette_scene.instantiate() as Node2D
		if roulette != null:
			if roulette.has_method("setup"):
				roulette.setup(player_node)
			var arena: Node = get_tree().current_scene
			if arena == null:
				arena = get_parent()
			if arena != null:
				arena.add_child(roulette)
	_shrink_and_free()


func _shrink_and_free() -> void:
	set_deferred("monitoring", false)
	if _spawn_tween:
		_spawn_tween.kill()
	var tween: Tween = create_tween().set_ignore_time_scale(true)
	tween.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	tween.tween_property(self, "scale", Vector2.ZERO, spawn_time) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)
