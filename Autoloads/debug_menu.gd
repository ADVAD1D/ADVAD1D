extends Node
## Steam Demo stub for DebugMenu (all debug overlays, shortcuts and scene jumps disabled).

const DEFAULT_TTL: float = 0.5

var only_debug_text: bool = true


func toggle() -> void:
	pass


func set_shown(_value: bool) -> void:
	pass


func watch(_node: Node, _property: String, _label: String = "") -> void:
	pass


func track(_label: String, _value: Variant) -> void:
	pass


func untrack(_label: String) -> void:
	pass


func register_ray(_from: Vector2, _to: Vector2, _hit: Vector2 = Vector2.INF, _ttl: float = DEFAULT_TTL) -> void:
	pass


func register_point(_pos: Vector2, _color: Color = Color.MAGENTA, _ttl: float = DEFAULT_TTL) -> void:
	pass
