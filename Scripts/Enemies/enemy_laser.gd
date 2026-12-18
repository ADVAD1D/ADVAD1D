extends Area2D
## Enemy Laser Projectile.
## This node is designed to be managed by `EnemyLaserPool`. Instead of using `queue_free()`, 
## it is activated and deactivated, hiding and disabling its physics/collision processing 
## until it is needed again, drastically saving CPU overhead.

const MOBILE_LIT_TEXTURE_PATH: String = "res://Assets/Sprites/enemy_laser_lit.png"
const MOBILE_WALL_IMPACT_SCENE_PATH: String = "res://Scenes/Particles/enemy_laser_impact.tscn"
static var _mobile_lit_texture: Texture2D
static var _mobile_wall_impact_scene: PackedScene

@export var speed = 1400
@export var enemy_laser_particles: PackedScene
var direction = Vector2.ZERO
var is_active: bool = false
## The enemy that fired it (set by ship_enemy after acquire; null for others). Lets a
## ship hit by its own laser, deflected by the player's shield, count for an achievement.
var shooter: Node = null
var is_reflected: bool = false
var _mobile_lit_applied: bool = false

## Wakes up the laser from the pool. Resets its position, direction, and colors,
## and turns on its physics processing and collision monitoring.
func activate(spawn_position: Vector2, start_direction: Vector2) -> void:
	shooter = null
	is_reflected = false
	global_position = spawn_position
	set_direction(start_direction)
	modulate = Color.WHITE # Resetear el color general
	
	# Restaurar material y color de luz: un láser reciclado no debe heredar nada de su uso
	# anterior (el color de la arena lo pone ArenaEnemySkin justo debajo)
	if has_node("Sprite2D"):
		get_node("Sprite2D").material = null
	# Mobile only: swap to pre-lit sprite (before ArenaEnemySkin) and free PointLight2D.
	# PC keeps enemy_laser.png + live PointLight2D completely untouched.
	if not _mobile_lit_applied and (GameManager.mobile_mode_active or OS.has_feature("mobile")):
		_apply_mobile_baked_light()
	var light: PointLight2D = get_node_or_null("PointLight2D") as PointLight2D
	if is_instance_valid(light) and not light.is_queued_for_deletion():
		light.color = Color.WHITE
	# The arena's enemy colour (pooled lasers move between arenas; arena 3 = original red)
	ArenaEnemySkin.apply(self)

	# Restaurar grupos por si fue rebotado por el escudo del jugador
	if is_in_group("lasers"):
		remove_from_group("lasers")
	if not is_in_group("enemy_laser"):
		add_to_group("enemy_laser")
		
	is_active = true
	show()
	set_physics_process(true)
	set_deferred("monitoring", true)
	set_deferred("monitorable", true)

## Puts the laser to sleep. Turns off physics and collision, and hides the sprite.
## Used by `EnemyLaserPool` when recycling.
func deactivate() -> void:
	is_active = false
	is_reflected = false
	direction = Vector2.ZERO
	set_physics_process(false)
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	hide()

# Kept for compatibility: used by laser_shield on reflect.
func start(start_direction: Vector2):
	set_direction(start_direction)

var _ray_query: PhysicsRayQueryParameters2D

func _ready() -> void:
	_ray_query = PhysicsRayQueryParameters2D.new()
	_ray_query.collide_with_areas = false
	_ray_query.collision_mask = 1
	
	# OPTIMIZATION: Disable PointLight2D shadows and force nearest filtering on web.
	# Mobile swaps to enemy_laser_lit*.png and frees PointLight2D completely.
	if GameManager.mobile_mode_active or OS.has_feature("mobile"):
		_apply_mobile_baked_light()
	elif OS.has_feature("web") or GameManager.force_web_mode:
		var light = get_node_or_null("PointLight2D")
		if light:
			light.shadow_enabled = false
			light.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _apply_mobile_baked_light() -> void:
	if _mobile_lit_applied:
		return
	_mobile_lit_applied = true
	if _mobile_lit_texture == null:
		_mobile_lit_texture = ResourceLoader.load(
				MOBILE_LIT_TEXTURE_PATH, "Texture2D") as Texture2D
	var sprite: Sprite2D = get_node_or_null("Sprite2D") as Sprite2D
	if _mobile_lit_texture != null and sprite != null:
		if sprite.has_meta(ArenaEnemySkin.META_ORIGINAL):
			sprite.remove_meta(ArenaEnemySkin.META_ORIGINAL)
		sprite.texture = _mobile_lit_texture
	var light: PointLight2D = get_node_or_null("PointLight2D") as PointLight2D
	if is_instance_valid(light):
		light.enabled = false
		light.hide()
		light.queue_free()

## Raycasts the current->next segment so fast bullets can't tunnel through the
## thin arena walls (StaticBody2D, which Area2D never physically stops against).
## Upon hit, it releases itself back to the pool instead of destroying itself.
func _physics_process(delta: float) -> void:
	var motion: Vector2 = direction * speed * delta
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	
	_ray_query.from = global_position
	_ray_query.to = global_position + motion
	
	var hit: Dictionary = space.intersect_ray(_ray_query)
	if hit and hit.collider is StaticBody2D:
		_spawn_impact_particles(hit.position)
		EnemyLaserPool.release(self)
		return
	global_position += motion

## Spawns the impact burst at the wall hit point. Parented to the arena so it
## outlives this bullet when it gets recycled back into the pool.
## Mobile uses the lightweight AnimatedSprite2D spritesheet on wall hits (while
## player-laser vs enemy-laser collisions in laser.gd keep CPUParticles2D).
func _spawn_impact_particles(at: Vector2) -> void:
	var impact_scene: PackedScene = enemy_laser_particles
	if GameManager.mobile_mode_active or OS.has_feature("mobile"):
		if _mobile_wall_impact_scene == null:
			_mobile_wall_impact_scene = ResourceLoader.load(
					MOBILE_WALL_IMPACT_SCENE_PATH, "PackedScene") as PackedScene
		if _mobile_wall_impact_scene != null:
			impact_scene = _mobile_wall_impact_scene
	if not impact_scene:
		return
	var particles = impact_scene.instantiate()
	particles.global_position = at
	get_parent().call_deferred("add_child", particles)

func set_direction(new_direction: Vector2):
	direction = new_direction
	rotation = direction.angle()

func _on_area_entered(area: Area2D) -> void:
	if (area.is_in_group("lasers") or area.is_in_group("enemies_death")):
		EnemyLaserPool.release(self)
