extends AudioStreamPlayer2D

func _ready() -> void:
	play()
	if not playing:
		queue_free()


func _on_finished() -> void:
	queue_free()
