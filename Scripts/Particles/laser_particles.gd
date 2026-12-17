extends AnimatedSprite2D
## Player laser impact spritesheet animation (replaces the old particle emitter on LaserZone hits).


func _ready() -> void:
	rotation = randf() * TAU
	play(&"impact")


func _on_animation_finished() -> void:
	queue_free()
