class_name MiniGemelaIndicator
extends Control
## Arenas 3 & 4 off-screen directional indicator for Mini GEMELAs (group "mini_bosses").
## Draws crisp crimson-red edge arrows + warning badges pointing toward every Mini GEMELA
## that is currently outside the camera view, scaling urgency (size, brightness, pulse speed)
## as one approaches the screen edge so it never ambushes the player unfairly.

const MARGIN_X: float = 24.0
const MARGIN_Y: float = 22.0
const ON_SCREEN_INSET: float = 6.0

const COL_BACK: Color = Color(0.11, 0.01, 0.025, 0.94)
const COL_RED: Color = Color(1.0, 0.20, 0.30, 1.0)
const COL_HOT: Color = Color(1.0, 0.72, 0.76, 1.0)
const COL_GLOW: Color = Color(1.0, 0.14, 0.24, 0.34)
const COL_WHITE: Color = Color(1.0, 0.95, 0.96, 1.0)

var _time: float = 0.0
var _had_drawn: bool = false


func _init() -> void:
	# Dedicated material keeps ArenaTint from mutating Arena 3's crisp crimson palette.
	material = CanvasItemMaterial.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Keep equal top-left anchors (0, 0) since _fit_to_viewport() owns position/size directly.
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_fit_to_viewport()
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_fit_to_viewport):
		vp.size_changed.connect(_fit_to_viewport)


func _fit_to_viewport() -> void:
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	position = Vector2.ZERO
	size = vp.get_visible_rect().size


func _process(delta: float) -> void:
	_time += delta
	var minis: Array[Node] = get_tree().get_nodes_in_group("mini_bosses")
	if not minis.is_empty():
		_had_drawn = true
		queue_redraw()
	elif _had_drawn:
		_had_drawn = false
		queue_redraw()


func _draw() -> void:
	var minis: Array[Node] = get_tree().get_nodes_in_group("mini_bosses")
	if minis.is_empty():
		return

	var vp: Viewport = get_viewport()
	if vp == null:
		return

	var canvas: Transform2D = vp.get_canvas_transform()
	var to_local_xf: Transform2D = get_global_transform().affine_inverse() * canvas
	var screen_rect: Rect2 = Rect2(Vector2.ZERO, size)
	var visible_rect: Rect2 = screen_rect.grow(-ON_SCREEN_INSET)
	var center: Vector2 = size * 0.5
	var half_w: float = maxf(center.x - MARGIN_X, 16.0)
	var half_h: float = maxf(center.y - MARGIN_Y, 16.0)

	var player: Node2D = get_tree().get_first_node_in_group("player") as Node2D

	for node in minis:
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		var boss: Node2D = node as Node2D
		if not boss.is_inside_tree() or not boss.is_visible_in_tree():
			continue
		if boss.has_method("is_dead") and boss.is_dead():
			continue

		var screen_pos: Vector2 = to_local_xf * boss.global_position
		if visible_rect.has_point(screen_pos):
			continue

		var dir: Vector2 = screen_pos - center
		if dir.length_squared() < 0.001:
			continue

		# Intersect ray from screen center to off-screen Mini GEMELA with safe inset rectangle.
		var tx: float = half_w / maxf(absf(dir.x), 0.0001)
		var ty: float = half_h / maxf(absf(dir.y), 0.0001)
		var edge_pos: Vector2 = (center + dir * minf(tx, ty)).round()
		var unit_dir: Vector2 = dir.normalized()

		# Urgency 0..1: stronger, larger, faster pulse as Mini GEMELA gets closer to the player.
		var dist: float = 1200.0
		if is_instance_valid(player):
			dist = boss.global_position.distance_to(player.global_position)
		var urgency: float = clampf(1.0 - (dist - 550.0) / 1450.0, 0.0, 1.0)
		var pulse_speed: float = lerpf(5.0, 14.0, urgency)
		var pulse: float = 0.5 + 0.5 * sin(_time * pulse_speed)
		var scale_k: float = lerpf(0.85, 1.12, urgency) * (0.94 + 0.12 * pulse)

		_draw_indicator(edge_pos, unit_dir, urgency, pulse, scale_k)


func _draw_indicator(edge_pos: Vector2, unit_dir: Vector2, urgency: float, pulse: float,
		scale_k: float) -> void:
	var perp: Vector2 = Vector2(-unit_dir.y, unit_dir.x)
	var main_col: Color = COL_RED.lerp(COL_HOT, urgency * 0.45 + pulse * 0.35)
	var glow_col: Color = Color(COL_GLOW.r, COL_GLOW.g, COL_GLOW.b,
			lerpf(0.22, 0.48, urgency) * (0.7 + 0.3 * pulse))

	# 1. Directional sharp arrowhead pointing straight at the Mini GEMELA.
	# Drawn as two strictly convex triangles so triangulation is always crisp at any angle.
	_draw_chevron(
		edge_pos + unit_dir * (7.5 * scale_k),
		edge_pos - unit_dir * (6.0 * scale_k) + perp * (7.5 * scale_k),
		edge_pos - unit_dir * (3.2 * scale_k),
		edge_pos - unit_dir * (6.0 * scale_k) - perp * (7.5 * scale_k),
		glow_col
	)
	_draw_chevron(
		edge_pos + unit_dir * (6.5 * scale_k),
		edge_pos - unit_dir * (5.3 * scale_k) + perp * (6.4 * scale_k),
		edge_pos - unit_dir * (2.6 * scale_k),
		edge_pos - unit_dir * (5.3 * scale_k) - perp * (6.4 * scale_k),
		COL_BACK
	)
	_draw_chevron(
		edge_pos + unit_dir * (5.5 * scale_k),
		edge_pos - unit_dir * (4.5 * scale_k) + perp * (5.5 * scale_k),
		edge_pos - unit_dir * (2.0 * scale_k),
		edge_pos - unit_dir * (4.5 * scale_k) - perp * (5.5 * scale_k),
		main_col
	)

	# 2. Compact warning diamond badge ("!") tucked inward so it never clips off the edge.
	var badge_center: Vector2 = (edge_pos - unit_dir * (11.5 * scale_k)).round()
	var br: float = 5.5 * clampf(scale_k, 0.9, 1.1)
	var badge_glow: PackedVector2Array = PackedVector2Array([
		badge_center + Vector2(0.0, -(br + 2.0)),
		badge_center + Vector2(br + 2.0, 0.0),
		badge_center + Vector2(0.0, br + 2.0),
		badge_center + Vector2(-(br + 2.0), 0.0),
	])
	var badge_outer: PackedVector2Array = PackedVector2Array([
		badge_center + Vector2(0.0, -br),
		badge_center + Vector2(br, 0.0),
		badge_center + Vector2(0.0, br),
		badge_center + Vector2(-br, 0.0),
	])
	var badge_inner: PackedVector2Array = PackedVector2Array([
		badge_center + Vector2(0.0, -(br - 1.4)),
		badge_center + Vector2(br - 1.4, 0.0),
		badge_center + Vector2(0.0, br - 1.4),
		badge_center + Vector2(-(br - 1.4), 0.0),
	])
	draw_colored_polygon(badge_glow, glow_col)
	draw_colored_polygon(badge_outer, main_col)
	draw_colored_polygon(badge_inner, COL_BACK)

	# Crisp pixel "!" inside the warning diamond.
	var excl_col: Color = COL_WHITE if (urgency > 0.55 and pulse > 0.5) else main_col
	draw_rect(Rect2(badge_center + Vector2(-0.5, -3.0), Vector2(1.5, 3.5)), excl_col)
	draw_rect(Rect2(badge_center + Vector2(-0.5, 1.5), Vector2(1.5, 1.5)), excl_col)


func _draw_chevron(tip: Vector2, wing_l: Vector2, notch: Vector2, wing_r: Vector2,
		color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([tip, wing_l, notch]), color)
	draw_colored_polygon(PackedVector2Array([tip, notch, wing_r]), color)
