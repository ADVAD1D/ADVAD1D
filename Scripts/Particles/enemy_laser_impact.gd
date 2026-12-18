extends AnimatedSprite2D
## Mobile-only enemy laser impact spritesheet animation for LaserZone hits.
## Tints itself to match the current arena's enemy laser colour (blue / green / red).

const ARENA_TINTS: Dictionary = {
	0: Color(0.22, 0.48, 1.0, 1.0),   # Arena 1: cobalt blue (distinct from player cyan)
	1: Color(0.18, 0.96, 0.28, 1.0),  # Arena 2: neon green
	3: Color(0.18, 0.96, 0.28, 1.0),  # Arena 4: neon green
}
const DEFAULT_TINT: Color = Color(1.0, 0.20, 0.24, 1.0) # Arena 3: crimson red


func _ready() -> void:
	modulate = ARENA_TINTS.get(GameManager.current_arena_index, DEFAULT_TINT)
	rotation = randf() * TAU
	play(&"impact")


func _on_animation_finished() -> void:
	queue_free()
