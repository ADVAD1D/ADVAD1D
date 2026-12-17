extends Area2D

const MOBILE_LIT_TEXTURE_PATH: String = "res://Assets/Sprites/shoot_lit.png"
static var _mobile_lit_texture: Texture2D

@export var speed = 2100
@export var enemy_laser_particles: PackedScene

var direction = Vector2.ZERO

@onready var sprite: Sprite2D = $Sprite2D
@onready var laser_light: PointLight2D = $PointLight2D

func _ready() -> void:
	# Mobile / web: use the pre-lit cyan sprite and free PointLight2D so firing bursts
	# never keeps dozens of 2D lights alive; PC keeps shoot.png + live PointLight2D untouched.
	if GameManager.mobile_mode_active or OS.has_feature("mobile") \
			or OS.has_feature("web") or GameManager.force_web_mode:
		if _mobile_lit_texture == null:
			_mobile_lit_texture = ResourceLoader.load(
					MOBILE_LIT_TEXTURE_PATH, "Texture2D") as Texture2D
		if _mobile_lit_texture != null and is_instance_valid(sprite):
			sprite.texture = _mobile_lit_texture
		if is_instance_valid(laser_light):
			laser_light.enabled = false
			laser_light.hide()
			laser_light.queue_free()

# Called when the node enters the scene tree for the first time.
func start(start_direction: Vector2):
	direction = start_direction
	rotation = direction.angle() + PI / 2

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	var unscaled_delta = delta / Engine.time_scale if Engine.time_scale > 0.0 else delta
	position += direction * speed * unscaled_delta

func _on_area_entered(area: Area2D) -> void:
	if area.is_in_group("asteroides"):
		queue_free() # Replace with function body.
	if area.is_in_group("enemy_laser"):
		
		if enemy_laser_particles:
			var enemy_particles_instance = enemy_laser_particles.instantiate()
			enemy_particles_instance.global_position = (global_position + area.global_position) / 2
			get_parent().call_deferred("add_child", enemy_particles_instance)

		EnemyLaserPool.release(area)
		queue_free()
