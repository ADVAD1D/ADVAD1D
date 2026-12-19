class_name ScorePopup
extends Node2D
## Floating arcade score popup ("+100", "+200", "+1000") spawned where an enemy is
## destroyed. Uses cached LabelSettings (fixed font size, scaled via Node2D) so FreeType
## never re-rasterizes glyphs mid-combat and mobile stays completely stutter-free.

const BASE_FONT_SIZE: int = 24
const MAX_ACTIVE_POPUPS: int = 24
const POPUP_GROUP: StringName = &"_score_popups"

const RISE_DISTANCE: float = 140.0
const TOTAL_DURATION: float = 0.65
const POP_IN_TIME: float = 0.10
const SETTLE_TIME: float = 0.12
const FADE_DELAY: float = 0.36
const FADE_TIME: float = 0.29

static var _styles: Array[LabelSettings] = []


static func spawn(tree: SceneTree, world_position: Vector2, points: int) -> void:
	if tree == null or points <= 0 or world_position == Vector2.INF:
		return
	var scene: Node = tree.current_scene
	if scene == null or not scene.is_inside_tree():
		return
	if tree.get_node_count_in_group(POPUP_GROUP) >= MAX_ACTIVE_POPUPS:
		return

	var popup := new()
	popup.add_to_group(POPUP_GROUP)
	popup.z_index = 40
	popup.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# Small random offset so simultaneous multi-kills (Scanner / QuadLaser) stay legible.
	var jitter := Vector2(randf_range(-28.0, 28.0), randf_range(-24.0, 12.0))
	popup.global_position = world_position + jitter
	popup.rotation = deg_to_rad(randf_range(-6.0, 6.0))

	var tier: int = _tier_for_points(points)
	var target_scale: float = _scale_for_tier(tier)

	var label := Label.new()
	label.text = "+%d" % points
	label.label_settings = _get_style(tier)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Centre the label around the Node2D origin so scale punches outward symmetrically.
	var box_size := Vector2(120.0, 32.0)
	label.size = box_size
	label.position = -box_size * 0.5
	popup.add_child(label)

	scene.call_deferred("add_child", popup)
	popup.call_deferred("_play_juice", target_scale)


func _play_juice(target_scale: float) -> void:
	if not is_inside_tree():
		return
	var start_scale := Vector2.ONE * (target_scale * 0.35)
	var overshoot_scale := Vector2.ONE * (target_scale * 1.35)
	var final_scale := Vector2.ONE * target_scale
	scale = start_scale

	var drift_x: float = randf_range(-24.0, 24.0)
	var end_pos: Vector2 = global_position + Vector2(drift_x, -RISE_DISTANCE)

	var scale_tween: Tween = create_tween()
	scale_tween.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	scale_tween.tween_property(self, "scale", overshoot_scale, POP_IN_TIME) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	scale_tween.tween_property(self, "scale", final_scale, SETTLE_TIME) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	var motion_tween: Tween = create_tween().set_parallel(true)
	motion_tween.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	motion_tween.tween_property(self, "global_position", end_pos, TOTAL_DURATION) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	motion_tween.tween_property(self, "modulate:a", 0.0, FADE_TIME) \
			.set_delay(FADE_DELAY).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	motion_tween.chain().tween_callback(queue_free)


static func _tier_for_points(points: int) -> int:
	if points >= 500:
		return 3
	if points >= 200:
		return 2
	if points >= 100:
		return 1
	return 0


static func _scale_for_tier(tier: int) -> float:
	match tier:
		3:
			return 4.8
		2:
			return 4.1
		1:
			return 3.5
		_:
			return 2.9


static func _get_style(tier: int) -> LabelSettings:
	if _styles.is_empty():
		_styles = [
			# Tier 0 (<=50, Asteroids): warm golden amber
			_make_style(Color(1.0, 0.90, 0.42), Color(0.35, 0.16, 0.0), Color(0.0, 0.0, 0.0, 0.75)),
			# Tier 1 (100, Enemy ships): bright neon cyan-white
			_make_style(Color(0.88, 1.0, 1.0), Color(0.0, 0.78, 1.0), Color(0.0, 0.22, 0.30, 0.85)),
			# Tier 2 (200-499, Saws / MachineGun / LaserGun): hot neon gold-orange
			_make_style(Color(1.0, 0.98, 0.38), Color(1.0, 0.36, 0.04), Color(0.30, 0.06, 0.0, 0.85)),
			# Tier 3 (500+, Bosses / High Arcade Multipliers): blazing magenta-white
			_make_style(Color(1.0, 1.0, 0.90), Color(1.0, 0.12, 0.72), Color(0.32, 0.0, 0.24, 0.90)),
		]
	return _styles[clampi(tier, 0, _styles.size() - 1)]


static func _make_style(fill: Color, outline: Color, shadow: Color) -> LabelSettings:
	var settings := LabelSettings.new()
	settings.font = FontManager.PIXEL_FONT
	settings.font_size = BASE_FONT_SIZE
	settings.font_color = fill
	settings.outline_size = 3
	settings.outline_color = outline
	settings.shadow_size = 3
	settings.shadow_color = shadow
	settings.shadow_offset = Vector2(1, 2)
	return settings
