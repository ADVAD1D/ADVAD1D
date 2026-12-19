extends CharacterBody2D

var speed: float = 300.0
var ideal_distance: float = 100.0
var fire_range: float = 1500.0 
var distance_margin: float = 50.0
var strafe_speed: float = 150.0
var strafe_influence: float = 0.6
var acceleration: float = 4.0
var friction: float = 2.0
var separation_strength: float = 100.0
var separation_radius: float = 75.0
var can_retreat: bool = true

@export var explosion_particles: PackedScene
## Gap (world units) between a boss's edge and the ship's centre: the ship never gets closer
## (arena 3's GEMELAs). About the ship's size plus some room.
@export var boss_margin: float = 100.0

## Extra distance past boss_margin where the ship already starts steering away.
const BOSS_STEER_ZONE: float = 150.0
## How hard that steering pushes, in multiples of the ship's speed.
const BOSS_PUSH_STRENGTH: float = 1.5
const EXPLOSION_SOUND: PackedScene = preload(
		"res://Assets/Audio/AudioScenes/ship_enemy_explosion.tscn")

var is_dying: bool = false

signal died

@onready var hitbox: Area2D = $Hitbox
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var shoot_marker: Marker2D = $Muzzle
@onready var laser_sound: AudioStreamPlayer2D = $EnemyLsrSound
@onready var separation_area = $SeparationArea
@onready var shoot_timer: Timer = $ShootTimer
@onready var engine_trail: GPUParticles2D = $EngineTrail

var current_shoot_timer: float = 0.2
var player: Node2D

# INSTANTIATED NODES INITIALIZATION PROTOCOL

# DANGER: NEVER modify node references (e.g., shoot_timer.wait_time) 
# directly inside the setup() function.
# 
# Why?: The Spawner executes setup() right after instantiate(), but 
# BEFORE calling add_child(). At that exact moment, the scene is not in the 
# SceneTree, so @onready variables are still 'null'. Attempting to access 
# them will cause an immediate crash (Base object 'Nil').
#
# THE RULE: setup() MUST ONLY be used to receive the configuration dictionary 
# and store those values in the script's global variables. Injecting that 
# data into the actual nodes must be done inside _ready(), when the 
# nodes are safely loaded into memory.


func setup(config: Dictionary):
	speed = config.get("speed", 250.0)
	_log_message(config)
	current_shoot_timer = config.get("shoot_timerate", 0.2)
	separation_radius = config.get("separation_radius", 75.0)
	separation_strength = config.get("separation_strength", 100.0)
	can_retreat = config.get("can_retreat", true)
	fire_range = config.get("fire_range", 1500.0)
	
	if shoot_timer != null:
		shoot_timer.wait_time = current_shoot_timer
	
func _ready() -> void:
	player = get_tree().get_first_node_in_group("player")
	hitbox.hit.connect(_on_hit)
	# The arena's enemy colour (sprite and engine trail)
	ArenaEnemySkin.apply(self)
	if is_instance_valid(shoot_timer):
		shoot_timer.wait_time = current_shoot_timer
		
	if is_instance_valid(separation_area):
		var col_shape = separation_area.get_node_or_null("CollisionShape2D")
		if col_shape and col_shape.shape is CircleShape2D:
			var new_shape = col_shape.shape.duplicate()
			new_shape.radius = separation_radius
			col_shape.shape = new_shape
	
	scale = Vector2.ZERO
	var tween = create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	tween.tween_property(self, "scale", Vector2(2.5, 2.5), 0.2)
	
func _log_message(args: Dictionary):
	if GameManager.is_debug_text == true:
		print_rich("[color=yellow][DEV LOG][/color] ", args)
	else:
		return
	
func _physics_process(delta: float) -> void:
	if not is_instance_valid(player):
		velocity = velocity.lerp(Vector2.ZERO, 1.0 - pow(0.9, delta * 60.0))
		move_and_slide()
		return
		
	var vector_to_player = player.global_position - global_position
	var distance_to_player = vector_to_player.length()

	var target_rotation = vector_to_player.angle() + PI / 2
	# 0.1 per tick at 60 ticks/s, kept the same at any physics tick rate
	rotation = lerp_angle(rotation, target_rotation, 1.0 - pow(0.9, delta * 60.0))

	var target_velocity = Vector2.ZERO

	if distance_to_player > ideal_distance + distance_margin:
		target_velocity = vector_to_player.normalized() * speed

	elif distance_to_player < ideal_distance - distance_margin and can_retreat:
		target_velocity = -vector_to_player.normalized() * speed
	else:
		target_velocity = vector_to_player.orthogonal().normalized() * strafe_speed
		shoot()
	
	if distance_to_player < fire_range:
		shoot()
	
	var separation_vector: Vector2 = Vector2.ZERO
	var neighbors = separation_area.get_overlapping_bodies()
	
	if not neighbors.is_empty():
		for neighbor in neighbors:
			separation_vector += (neighbor.global_position - global_position)
		
		separation_vector = -separation_vector.normalized()

	target_velocity += separation_vector * separation_strength
	target_velocity += _boss_push() * speed * BOSS_PUSH_STRENGTH

	velocity = velocity.lerp(target_velocity, acceleration * delta)
	move_and_slide()
	_keep_out_of_bosses()

## Arena 3's GEMELAs ("bosses" group): the ship is pushed away when it gets within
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

func shoot() -> void:
	if shoot_timer.is_stopped():
		#UP for direction of the laser in instance
		#Indica la dirección del laser en su instancia
		var fire_direction = Vector2.UP.rotated(rotation)
		# ship center as origin: blocks the shot when flush against a wall
		var laser = EnemyLaserPool.acquire(get_parent(), shoot_marker.global_position,
				fire_direction, global_position)
		if laser:
			laser.shooter = self

		shoot_timer.start()
		laser_sound.play()

func _draw() -> void:
	if GameManager.show_debug == false:
		return
	else:
		var circle_color = Color.RED
		circle_color.a = 0.3
		draw_circle(Vector2.ZERO, fire_range, circle_color)

func _on_hit(area_collided: Area2D) -> void:
	if is_dying:
		return
	if area_collided.is_in_group("lasers"):
		GameManager.add_score(100, global_position)
		GameManager.report_enemy_shot()
		# Its own laser, sent back by the player's shield (RETURN TO SENDER achievement)
		if area_collided.get("shooter") == self:
			AchievementManager.add_stat(&"own_laser_kills")
		_dispose_laser(area_collided)
		die_and_respawn()
	elif area_collided.is_in_group("allies"):
		die_and_respawn()

## Removes a laser that hit the ship. Enemy lasers deflected by the shield belong to
## EnemyLaserPool, so they go back to it (queue_free would take them out of the pool).
func _dispose_laser(laser: Area2D) -> void:
	if laser.has_method("deactivate"):
		EnemyLaserPool.release(laser)
	else:
		laser.queue_free()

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
	
	set_physics_process(false)
	
	collision_shape.set_deferred("disabled", true)
	shoot_marker.set_deferred("disabled", true)
	
	var particles_instance = explosion_particles.instantiate()
	ArenaEnemySkin.apply(particles_instance)
	particles_instance.global_position = global_position
	get_parent().call_deferred("add_child", particles_instance)
	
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
	
	set_physics_process(false)
	collision_shape.set_deferred("disabled", true)
	shoot_marker.set_deferred("disabled", true)
	
	# OPTIMIZATION: Stagger the explosions randomly over 0.2s so they don't all instantiate
	# on the exact same frame when clearing the board, preventing massive lag spikes.
	await get_tree().create_timer(randf_range(0.01, 0.25)).timeout
	# The scene may have been reloaded meanwhile (timeout or death right after the board was
	# cleared): out of the tree get_tree() is null, and the old scene frees this ship anyway
	if not is_inside_tree():
		return

	hide()
	
	var particles_instance = explosion_particles.instantiate()
	ArenaEnemySkin.apply(particles_instance)
	particles_instance.global_position = global_position
	get_parent().call_deferred("add_child", particles_instance)
	
	var sound: AudioStreamPlayer2D = _play_explosion_sound()
	if sound and not sound.playing:
		sound.queue_free()
	queue_free()
