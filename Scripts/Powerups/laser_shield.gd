extends Area2D

const IMPACT_SCENE_PATH: String = "res://Scenes/Particles/laser_particles.tscn"
const IMPACT_COOLDOWN_MS: int = 120
const IMPACT_SCALE: Vector2 = Vector2(1.5, 1.5)
static var _impact_scene: PackedScene

@export var animated_sprites: Array[AnimatedSprite2D]
@export var duration_timer: Timer
@export var laser_shield_particles: PackedScene
@export var shield_break_particles: PackedScene

@onready var spawn_time: float = 0.1
@onready var metal_sound: AudioStreamPlayer2D = $BreakSound

var last_impact_time: int = 0
var _is_expired: bool = false

# Called when the node enters the scene tree for the first time.
func _ready() -> void: 
	duration_timer.wait_time += ArcadeManager.get_shield_bonus_duration()
	duration_timer.timeout.connect(_on_timeout)
	duration_timer.start()
	if not ArcadeManager.skill_upgraded.is_connected(_on_arcade_skill_upgraded):
		ArcadeManager.skill_upgraded.connect(_on_arcade_skill_upgraded)
	area_entered.connect(_on_area_entered)
	
	scale = Vector2.ZERO
	var tween = create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	tween.tween_property(self, "scale", Vector2(1.5, 1.5), spawn_time)


func _on_arcade_skill_upgraded(skill_id: StringName, _new_level: int) -> void:
	if skill_id == &"shield" and not _is_expired and is_instance_valid(duration_timer):
		var new_left: float = duration_timer.time_left + ArcadeManager.SHIELD_DURATION_STEP
		duration_timer.start(new_left)
	
func _on_timeout() -> void:
	if _is_expired:
		return
	_is_expired = true
	remove_from_group("player_shield")
	if is_instance_valid(duration_timer):
		duration_timer.stop()
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	hide()
	
	if shield_break_particles:
		call_deferred("_spawn_break_particles", global_position)
		
	metal_sound.play()
	await metal_sound.finished
	queue_free()

func play_all(animation_name: String):
	for sprite in animated_sprites:
		if is_instance_valid(sprite):
			sprite.play(animation_name)

func _on_area_entered(area: Area2D):
	if _is_expired:
		return
	if area.is_in_group("enemy_laser"):
		# Guard synchronously against multi-collider double bounces before deferred group swap.
		if area.get("is_reflected"):
			return
		area.set("is_reflected", true)

		var current_time: int = Time.get_ticks_msec()
		if current_time - last_impact_time > IMPACT_COOLDOWN_MS:
			play_all("break")
			call_deferred("_spawn_laser_particles", area.global_position)
			metal_sound.play()
			last_impact_time = current_time

		if area.has_method("set_direction"):
			# Synchronous bounce avoids per-laser Callable allocation spikes under heavy fire.
			var normal: Vector2 = (area.global_position - global_position).normalized()
			if normal == Vector2.ZERO:
				normal = Vector2.UP
			var reflected: Vector2 = area.direction.bounce(normal)
			if reflected.dot(normal) < 0.0:
				reflected = normal
			area.set_direction(reflected)

			# Groups MUST be changed deferred to avoid corrupting the physics engine state.
			area.call_deferred("remove_from_group", "enemy_laser")
			area.call_deferred("add_to_group", "lasers")

	elif area.is_in_group("saws"):
		Callable(area, "die_and_respawn").call_deferred()

func _spawn_laser_particles(spawn_pos: Vector2):
	if not is_inside_tree() or get_parent() == null:
		return
	if _impact_scene == null:
		_impact_scene = ResourceLoader.load(
				IMPACT_SCENE_PATH, "PackedScene") as PackedScene
	if _impact_scene != null:
		var fx: Node2D = _impact_scene.instantiate()
		fx.scale = IMPACT_SCALE
		get_parent().add_sibling(fx)
		fx.global_position = spawn_pos
		
func _spawn_break_particles(spawn_pos: Vector2):
	if not is_inside_tree() or get_parent() == null:
		return
	var explosion = shield_break_particles.instantiate()
	get_parent().add_sibling(explosion)
	explosion.global_position = spawn_pos
