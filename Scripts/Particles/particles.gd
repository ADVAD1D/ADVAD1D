extends AnimatedSprite2D
## Asteroid explosion spritesheet animation (replaces CPUParticles2D on both PC and mobile).


func _ready() -> void:
	rotation = randf() * TAU
	flip_h = randf() < 0.5
	play(&"explode")


func _on_animation_finished() -> void:
	queue_free()
