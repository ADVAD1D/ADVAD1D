extends CharacterBody2D
## Arena 3 probabilistic hunter ship: normally holds fire while stalking and dashing toward the
## player, then unleashes 0.3s-interval laser bursts once close enough. Leaves through a portal
## after a short active window if not destroyed first.

signal died

const BOSS_STEER_ZONE: float = 150.0
const BOSS_PUSH_STRENGTH: float = 1.5
const EXPLOSION_SOUND: PackedScene = preload(
		"res://Assets/Audio/AudioScenes/ship_enemy_explosion.tscn")
const TARGET_SCALE: Vector2 = Vector2(2.5, 2.5)
const DASH_AFTERIMAGE_COLOR: Color = Color(1.8, 0.35, 0.35, 0.65)

@export var explosion_particles: PackedScene
@export var portal_scene: PackedScene
## Gap (world units) between a boss's edge and the ship's centre (arena 3's mini GEMELAs).
@export var boss_margin: float = 100.0
@export var score_value: int = 150

@export_group("Movement")
@export var speed: float = 420.0
@export var preferred_range: float = 520.0
@export var strafe_speed: float = 380.0
@export var min_move_speed: float = 280.0
@export var acceleration: float = 6.0
@export var separation_strength: float = 150.0
@export var separation_radius: float = 150.0

@export_group("Machine Gun Burst")
## Proximity radius (world units) within which the ship opens fire in bursts.
@export var fire_range: float = 950.0
## Delay between shots inside a burst (seconds, rapid-fire machine gun cadence).
@export var burst_fire_interval: float = 0.1
@export var burst_min_shots: int = 6
@export var burst_max_shots: int = 9
## Quiet hunting time between bursts (seconds).
@export var burst_cooldown_min: float = 1.8
@export var burst_cooldown_max: float = 3.0

@export_group("Dash")
@export var dash_speed_multiplier: float = 2.4
@export var dash_duration: float = 0.16
@export var dash_cooldown_min: float = 2.2
@export var dash_cooldown_max: float = 3.8
## Minimum distance to the player before dashing to close the gap.
@export var dash_trigger_distance: float = 420.0
@export var dash_afterimage_count: int = 3
@export var dash_afterimage_lifetime: float = 0.3

@export_group("Lifetime")
## Short presence window (seconds) before retreating via portal. 0 disables auto-despawn.
@export var active_duration: float = 12.0

var is_dying: bool = false
var player: Node2D

var _strafe_dir: float = 1.0
var _is_dashing: bool = false
var _dash_time_left: float = 0.0
var _dash_cooldown: float = 0.0
var _dash_velocity: Vector2 = Vector2.ZERO
var _afterimage_timer: float = 0.0
var _afterimages_left: int = 0
var _burst_shots_left: int = 0
var _burst_cooldown: float = 0.0
var _time_remaining: float = 0.0

@onready var hitbox: Area2D = $Hitbox
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var sprite: Sprite2D = $Sprite2D
@onready var shoot_marker: Marker2D = $Muzzle
@onready var laser_sound: AudioStreamPlayer2D = $EnemyLsrSound
@onready var separation_area: Area2D = $SeparationArea
@onready var shoot_timer: Timer = $ShootTimer
@onready var engine_trail: GPUParticles2D = $EngineTrail


## Called by the spawner before add_child(): stores config values only (never touches @onready).
func setup(config: Dictionary) -> void:
	if config.has("speed"):
		speed = maxf(float(config["speed"]), 400.0)
	if config.has("separation_radius"):
		separation_radius = float(config["separation_radius"])
	if config.has("separation_strength"):
		separation_strength = float(config["separation_strength"])
	if config.has("active_duration"):
		active_duration = float(config["active_duration"])


func _ready() -> void:
	player = get_tree().get_first_node_in_group("player")
	hitbox.hit.connect(_on_hit)
	ArenaEnemySkin.apply(self)

	if is_instance_valid(shoot_timer):
		shoot_timer.one_shot = true
		shoot_timer.wait_time = burst_fire_interval

	if is_instance_valid(separation_area):
		var col_shape: CollisionShape2D = separation_area.get_node_or_null("CollisionShape2D")
		if col_shape and col_shape.shape is CircleShape2D:
			var new_shape: CircleShape2D = col_shape.shape.duplicate()
			new_shape.radius = separation_radius
			col_shape.shape = new_shape

	_strafe_dir = 1.0 if randf() < 0.5 else -1.0
	_burst_cooldown = randf_range(0.6, 1.2)
	_dash_cooldown = randf_range(1.2, 2.2)
	_time_remaining = active_duration

	if is_instance_valid(player):
		var start_dir: Vector2 = (player.global_position - global_position).normalized()
		if start_dir == Vector2.ZERO:
			start_dir = Vector2.RIGHT
		velocity = start_dir * speed
	else:
		velocity = Vector2.RIGHT.rotated(randf() * TAU) * min_move_speed

	scale = Vector2.ZERO
	var tween: Tween = create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	tween.tween_property(self, "scale", TARGET_SCALE, 0.2)


func _physics_process(delta: float) -> void:
	if is_dying:
		return

	if active_duration > 0.0:
		_time_remaining -= delta
		var finish_grace: bool = _burst_shots_left <= 0 and not _is_dashing
		if (_time_remaining <= 0.0 and finish_grace) or _time_remaining <= -2.0:
			_despawn_after_timeout()
			return

	if not is_instance_valid(player):
		if velocity.length() < min_move_speed:
			var cruise_dir: Vector2 = velocity.normalized()
			if cruise_dir == Vector2.ZERO:
				cruise_dir = Vector2.UP.rotated(rotation)
			velocity = cruise_dir * min_move_speed
		move_and_slide()
		_handle_wall_bounce()
		return

	var vector_to_player: Vector2 = player.global_position - global_position
	var distance_to_player: float = vector_to_player.length()
	var dir_to_player: Vector2 = vector_to_player / maxf(distance_to_player, 0.001)
	var orbit_dir: Vector2 = dir_to_player.orthogonal() * _strafe_dir

	if _is_dashing:
		_process_dash(delta)
		return

	var target_rotation: float = vector_to_player.angle() + PI / 2.0
	var turn_factor: float = 0.84 if _burst_shots_left > 0 else 0.88
	rotation = lerp_angle(rotation, target_rotation, 1.0 - pow(turn_factor, delta * 60.0))

	_dash_cooldown = maxf(_dash_cooldown - delta, 0.0)
	if _dash_cooldown <= 0.0 and _burst_shots_left <= 0 \
			and distance_to_player > dash_trigger_distance:
		_start_dash(dir_to_player)
		return

	_update_burst_fire(delta, distance_to_player)

	# Always blend orbital strafing with radial steering so the ship curves continuously
	# around the player and never brakes through zero velocity (even while firing bursts).
	var target_velocity: Vector2 = Vector2.ZERO
	if distance_to_player > preferred_range:
		target_velocity = (dir_to_player * 0.85 + orbit_dir * 0.45).normalized() * speed
	elif distance_to_player < preferred_range * 0.55:
		target_velocity = (-dir_to_player * 0.65 + orbit_dir * 0.85).normalized() * speed
	else:
		target_velocity = orbit_dir * maxf(strafe_speed, speed * 0.85)

	var separation_vector: Vector2 = Vector2.ZERO
	var neighbors: Array[Node2D] = separation_area.get_overlapping_bodies()
	if not neighbors.is_empty():
		for neighbor in neighbors:
			if neighbor != self:
				separation_vector += (neighbor.global_position - global_position)
		if separation_vector.length_squared() > 0.001:
			separation_vector = -separation_vector.normalized()

	target_velocity += separation_vector * separation_strength
	target_velocity += _boss_push() * speed * BOSS_PUSH_STRENGTH

	if target_velocity.length() < min_move_speed:
		var fallback_dir: Vector2 = target_velocity.normalized()
		if fallback_dir == Vector2.ZERO:
			fallback_dir = orbit_dir
		target_velocity = fallback_dir * min_move_speed

	velocity = velocity.lerp(target_velocity, clampf(acceleration * delta, 0.0, 1.0))
	if velocity.length() < min_move_speed:
		var move_dir: Vector2 = velocity.normalized()
		if move_dir == Vector2.ZERO:
			move_dir = target_velocity.normalized()
		velocity = move_dir * min_move_speed

	move_and_slide()
	_handle_wall_bounce()
	_keep_out_of_bosses()

	if GameManager.show_debug:
		queue_redraw()


func _handle_wall_bounce() -> void:
	if get_slide_collision_count() <= 0:
		return
	var normal: Vector2 = get_slide_collision(0).get_normal()
	var bounce_dir: Vector2 = velocity.bounce(normal).normalized()
	if bounce_dir == Vector2.ZERO:
		bounce_dir = normal
	velocity = bounce_dir * maxf(velocity.length(), min_move_speed)
	_strafe_dir = -_strafe_dir


func _start_dash(dir_to_player: Vector2) -> void:
	_is_dashing = true
	_dash_time_left = dash_duration
	_dash_cooldown = randf_range(dash_cooldown_min, dash_cooldown_max)
	var lunge_dir: Vector2 = dir_to_player.rotated(randf_range(-0.32, 0.32)).normalized()
	rotation = lunge_dir.angle() + PI / 2.0
	_dash_velocity = lunge_dir * speed * dash_speed_multiplier
	_afterimages_left = 2 if GameManager.mobile_mode_active else dash_afterimage_count
	if _afterimages_left > 0:
		_spawn_dash_afterimage()
		_afterimage_timer = dash_duration / float(_afterimages_left)


func _process_dash(delta: float) -> void:
	_dash_time_left -= delta
	_afterimage_timer -= delta
	if _afterimages_left > 0 and _afterimage_timer <= 0.0:
		_afterimage_timer = dash_duration / float(maxi(dash_afterimage_count, 1))
		_spawn_dash_afterimage()
	velocity = _dash_velocity
	move_and_slide()
	if get_slide_collision_count() > 0:
		var normal: Vector2 = get_slide_collision(0).get_normal()
		_dash_velocity = _dash_velocity.bounce(normal).normalized() * _dash_velocity.length()
		velocity = _dash_velocity
		_strafe_dir = -_strafe_dir
	_keep_out_of_bosses()
	if _dash_time_left <= 0.0:
		_is_dashing = false
		velocity = _dash_velocity.normalized() * speed


func _spawn_dash_afterimage() -> void:
	var parent: Node = get_parent()
	_afterimages_left -= 1
	if parent == null or sprite == null or sprite.texture == null or not is_inside_tree():
		return
	var ghost := Sprite2D.new()
	ghost.texture = sprite.texture
	ghost.centered = sprite.centered
	ghost.offset = sprite.offset
	ghost.z_index = z_index - 1
	ghost.modulate = DASH_AFTERIMAGE_COLOR
	parent.add_child(ghost)
	ghost.global_transform = sprite.global_transform
	var fade: Tween = ghost.create_tween()
	fade.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	fade.tween_property(ghost, "modulate:a", 0.0, dash_afterimage_lifetime).set_ease(Tween.EASE_OUT)
	fade.tween_callback(ghost.queue_free)


func _update_burst_fire(delta: float, distance_to_player: float) -> void:
	if _burst_shots_left > 0:
		if distance_to_player > fire_range * 1.25:
			_burst_shots_left = 0
			_burst_cooldown = randf_range(burst_cooldown_min, burst_cooldown_max) * 0.6
			return
		if shoot_timer.is_stopped():
			_fire_burst_shot()
		return

	_burst_cooldown = maxf(_burst_cooldown - delta, 0.0)
	if _burst_cooldown <= 0.0 and distance_to_player <= fire_range:
		_burst_shots_left = randi_range(burst_min_shots, burst_max_shots)
		if shoot_timer.is_stopped():
			_fire_burst_shot()


func _fire_burst_shot() -> void:
	var fire_direction: Vector2 = Vector2.UP.rotated(rotation)
	var laser = EnemyLaserPool.acquire(
			get_parent(), shoot_marker.global_position, fire_direction, global_position)
	if laser:
		laser.shooter = self
	shoot_timer.wait_time = burst_fire_interval
	shoot_timer.start()
	laser_sound.play()
	_burst_shots_left = maxi(_burst_shots_left - 1, 0)
	if _burst_shots_left == 0:
		_burst_cooldown = randf_range(burst_cooldown_min, burst_cooldown_max)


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


func _draw() -> void:
	if not GameManager.show_debug:
		return
	var circle_color: Color = Color.RED
	circle_color.a = 0.25
	draw_circle(Vector2.ZERO, fire_range / TARGET_SCALE.x, circle_color)


func _on_hit(area_collided: Area2D) -> void:
	if is_dying:
		return
	if area_collided.is_in_group("lasers"):
		GameManager.add_score(score_value, global_position)
		GameManager.report_enemy_shot()
		if area_collided.get("shooter") == self:
			AchievementManager.add_stat(&"own_laser_kills")
		_dispose_laser(area_collided)
		die_and_respawn()
	elif area_collided.is_in_group("allies"):
		die_and_respawn()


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


func _disable_combat() -> void:
	set_physics_process(false)
	collision_shape.set_deferred("disabled", true)
	hitbox.set_deferred("monitoring", false)
	hitbox.set_deferred("monitorable", false)
	if is_instance_valid(engine_trail):
		engine_trail.emitting = false


func _despawn_after_timeout() -> void:
	if is_dying:
		return
	is_dying = true
	_disable_combat()
	if portal_scene != null and get_parent() != null:
		var portal: Node2D = portal_scene.instantiate()
		get_parent().call_deferred("add_child", portal)
		portal.set_deferred("global_position", global_position)
	var tween: Tween = create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	tween.tween_property(self, "scale", Vector2.ZERO, 0.25)
	await tween.finished
	if not is_inside_tree():
		return
	died.emit(self)
	queue_free()


func die_and_respawn() -> void:
	if is_dying:
		return
	is_dying = true
	_disable_combat()

	if explosion_particles != null and get_parent() != null:
		var particles_instance: Node2D = explosion_particles.instantiate()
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


func die_silently() -> void:
	if is_dying:
		return
	is_dying = true
	_disable_combat()

	await get_tree().create_timer(randf_range(0.01, 0.25)).timeout
	if not is_inside_tree():
		return

	hide()
	if explosion_particles != null and get_parent() != null:
		var particles_instance: Node2D = explosion_particles.instantiate()
		ArenaEnemySkin.apply(particles_instance)
		particles_instance.global_position = global_position
		get_parent().call_deferred("add_child", particles_instance)

	var sound: AudioStreamPlayer2D = _play_explosion_sound()
	if sound and not sound.playing:
		sound.queue_free()
	queue_free()
