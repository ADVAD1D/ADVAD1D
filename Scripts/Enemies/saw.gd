extends Area2D

@export var speed: float = 700.0
@export var acceleration: float = 3.0
@export var rotation_speed: float = 1000.0
@export var separation_strength: float = 150.0
@export var saw_particles: PackedScene
## Gap (world units) between a boss's edge and the saw's centre: the saw never gets closer
## (arena 3's GEMELAs). About the saw's radius plus some room.
@export var boss_margin: float = 130.0

@export_group("Proximity speed")
## Speed multiplier when the saw is at proximity_near (or closer) to the player, per arena
## (index = GameManager.current_arena_index: arena 1, 2, 3, 4). 1.0 turns the effect off;
## an arena past the end of the list uses 1.0.
@export var proximity_max_multiplier_by_arena: Array[float] = [1.0, 1.05, 1.06, 1.07]
## Distance (world units) from the player where the saw reaches the full multiplier.
@export var proximity_near: float = 250.0
## Distance (world units) from the player where the boost starts; farther it moves at its base speed.
@export var proximity_far: float = 1000.0
@export_group("")

## Extra distance past boss_margin where the saw already starts steering away.
const BOSS_STEER_ZONE: float = 150.0
## How hard that steering pushes, in multiples of the saw's speed.
const BOSS_PUSH_STRENGTH: float = 1.5
const EXPLOSION_SOUND: PackedScene = preload(
		"res://Assets/Audio/AudioScenes/saw_explosion_sound.tscn")
const MOBILE_LIT_TEXTURE_PATH: String = "res://Assets/Sprites/saw1_lit.png"
static var _mobile_lit_texture: Texture2D

signal died

@onready var separation_area: Area2D = $SeparationArea
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var trail: GPUParticles2D = $Trail

var player: Node2D
## This arena's entry of proximity_max_multiplier_by_arena, read in _ready.
var proximity_max_multiplier: float = 1.0
var current_velocity: Vector2 = Vector2.ZERO
var is_dying: bool = false

func setup(config: Dictionary):
	speed = config.get("speed", 700.0)

func _ready() -> void:
	player = get_tree().get_first_node_in_group("player")
	var is_mobile: bool = GameManager.mobile_mode_active or OS.has_feature("mobile")
	var arena: int = GameManager.current_arena_index
	# Mobile only: swap to pre-lit sprite (before ArenaEnemySkin recolors it) and free PointLight2D.
	# PC keeps saw1.png + live PointLight2D completely untouched.
	if is_mobile:
		_apply_mobile_baked_light()
		# Arena 3 mobile: free the continuous Trail GPUParticles2D to reduce GPU load.
		if arena == 2 and is_instance_valid(trail):
			trail.emitting = false
			trail.hide()
			remove_child(trail)
			trail.queue_free()
			trail = null
	# The arena's enemy colour (sprite, trail and light)
	ArenaEnemySkin.apply(self)
	rotation_speed = randf_range(1400.0, 1600.0)
	speed = randf_range(900.0, 1000.0)
	if arena >= 0 and arena < proximity_max_multiplier_by_arena.size():
		proximity_max_multiplier = proximity_max_multiplier_by_arena[arena]

	scale = Vector2.ZERO
	var tween = create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	tween.tween_property(self, "scale", Vector2(1.0, 1.0), 0.2)

	if is_mobile and is_instance_valid(trail):
		trail.lifetime = 0.2


func _apply_mobile_baked_light() -> void:
	if _mobile_lit_texture == null:
		_mobile_lit_texture = ResourceLoader.load(
				MOBILE_LIT_TEXTURE_PATH, "Texture2D") as Texture2D
	var sprite: Sprite2D = get_node_or_null("Sprite2D") as Sprite2D
	if _mobile_lit_texture != null and sprite != null:
		sprite.texture = _mobile_lit_texture
	var light: PointLight2D = get_node_or_null("PointLight2D") as PointLight2D
	if is_instance_valid(light):
		light.enabled = false
		light.hide()
		light.queue_free()

func _physics_process(delta: float) -> void:
	rotation_degrees += rotation_speed * delta

	var target_velocity = Vector2.ZERO
	var current_speed: float = speed
	if is_instance_valid(player):
		var direction_to_player = global_position.direction_to(player.global_position)
		# Faster the closer it gets to the player
		current_speed = speed * _proximity_multiplier(global_position.distance_to(player.global_position))
		target_velocity = direction_to_player * current_speed

	var separation_vector = Vector2.ZERO
	var neighbors = separation_area.get_overlapping_areas()
	
	if not neighbors.is_empty():
		for neighbor_area in neighbors:
			separation_vector += (neighbor_area.global_position - global_position)
		
		separation_vector = -separation_vector.normalized()

	target_velocity += separation_vector * separation_strength
	target_velocity += _boss_push() * current_speed * BOSS_PUSH_STRENGTH

	current_velocity = current_velocity.lerp(target_velocity, acceleration * delta)
	global_position += current_velocity * delta
	_keep_out_of_bosses()


## 1.0 at proximity_far or farther, proximity_max_multiplier at proximity_near or closer,
## a straight ramp in between.
func _proximity_multiplier(distance: float) -> float:
	if proximity_far <= proximity_near:
		return 1.0
	var closeness: float = 1.0 - clampf((distance - proximity_near) / (proximity_far - proximity_near), 0.0, 1.0)
	return lerpf(1.0, proximity_max_multiplier, closeness)


## Arena 3's GEMELAs ("bosses" group): the saw is pushed away when it gets within
## BOSS_STEER_ZONE of the boss_margin limit, harder the closer it gets.
func _boss_push() -> Vector2:
	var push: Vector2 = Vector2.ZERO
	for boss in get_tree().get_nodes_in_group("bosses"):
		if not boss.has_method("get_avoid_radius"):
			continue
		var away: Vector2 = global_position - boss.global_position
		var limit: float = boss.get_avoid_radius() + boss_margin
		var distance: float = away.length()
		if limit > boss_margin and distance < limit + BOSS_STEER_ZONE and distance > 0.001:
			push += away / distance * (1.0 - maxf(distance - limit, 0.0) / BOSS_STEER_ZONE)
	return push


## Never closer than boss_margin to a boss's edge (it used to fly under them).
func _keep_out_of_bosses() -> void:
	for boss in get_tree().get_nodes_in_group("bosses"):
		if not boss.has_method("get_avoid_radius"):
			continue
		var radius: float = boss.get_avoid_radius()
		if radius <= 0.0:
			continue
		var away: Vector2 = global_position - boss.global_position
		var limit: float = radius + boss_margin
		if away.length() < limit:
			if away.length() < 0.001:
				away = Vector2.RIGHT
			global_position = boss.global_position + away.normalized() * limit


func _on_area_entered(area: Area2D) -> void:
	if is_dying:
		return
	if (area.is_in_group("lasers") or area.is_in_group("enemies_death") or area.is_in_group("allies")):
		if area.is_in_group("lasers"):
			# Enemy lasers deflected by the shield belong to EnemyLaserPool
			if area.has_method("deactivate"):
				EnemyLaserPool.release(area)
			else:
				area.queue_free()
			GameManager.add_score(200, global_position)
			GameManager.report_enemy_shot()
		# Only saws the player destroys count (the arena's death zone doesn't)
		if not area.is_in_group("enemies_death"):
			AchievementManager.add_stat(&"saws_destroyed")
		die_and_respawn()

func _play_explosion_sound() -> AudioStreamPlayer2D:
	if not is_inside_tree():
		return null
	var parent: Node = get_tree().current_scene
	if parent == null:
		parent = get_parent()
	if parent == null:
		return null
	var sound: AudioStreamPlayer2D = EXPLOSION_SOUND.instantiate()
	parent.add_child(sound)
	sound.global_position = global_position
	sound.play()
	return sound

func die_and_respawn():
	if is_dying:
		return
	is_dying = true
	collision_shape.set_deferred("disabled", true)
	
	var saw_particles_instance = saw_particles.instantiate()
	ArenaEnemySkin.apply(saw_particles_instance)
	add_sibling(saw_particles_instance)
	saw_particles_instance.position = position
	
	hide()
	var sound: AudioStreamPlayer2D = _play_explosion_sound()
	if sound:
		if sound.playing:
			await sound.finished
		else:
			sound.queue_free()
	if not is_inside_tree():
		return
	died.emit(self)
	queue_free()

func die_silently():
	if is_dying:
		return
	is_dying = true
	
	collision_shape.set_deferred("disabled", true)
	
	# OPTIMIZATION: Stagger the explosions randomly over 0.2s to prevent lag spikes on mobile
	await get_tree().create_timer(randf_range(0.01, 0.25)).timeout
	# The scene may have been reloaded meanwhile: out of the tree get_tree() is null, and the
	# old scene frees this saw anyway
	if not is_inside_tree():
		return

	hide()
	
	var saw_particles_instance = saw_particles.instantiate()
	ArenaEnemySkin.apply(saw_particles_instance)
	add_sibling(saw_particles_instance)
	saw_particles_instance.position = position
	
	var sound: AudioStreamPlayer2D = _play_explosion_sound()
	if sound and not sound.playing:
		sound.queue_free()
	queue_free()
