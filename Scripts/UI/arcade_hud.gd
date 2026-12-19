extends Control
## Arcade mode HUD, a child of the HUD: run score, multiplier with its combo bar, the
## diamonds wallet, and a summary of the previous run after a death. Hidden outside
## arcade mode. The nodes are built in code; tweak the layout through the exports.

const DIAMOND_TEXTURE: Texture2D = preload("res://Assets/Sprites/Arcade/diamond.png")
const DIAMOND_SOUND: AudioStream = preload(
	"res://Assets/Audio/171696__nenadsimic__picked-coin-echo.wav"
)
const TEXT_DARK: Color = Color(0, 0.1457, 0.1457)
const CYAN: Color = Color(0, 1, 1)
const LIGHT: Color = Color(0.635, 1.0, 1.0)
const DIM: Color = Color(0.553, 0.706, 0.682)
const GOLD: Color = Color(1.0, 0.80, 0.28)
const GOLD_DARK: Color = Color(0.22, 0.14, 0.02)
const PINK: Color = Color(1.0, 0.184, 0.69)
const PINK_DARK: Color = Color(0.165, 0.05, 0.14)
const PINK_SHADOW: Color = Color(0.32, 0.02, 0.2)

## Every [font size, outlined] _label() is called with. The shader warm-up rasterizes their
## glyphs during the splash (text_styles()): labels built in code are in no scene it reads,
## and the first arcade entry spent ~8 ms of one frame on them. Keep it in sync.
const TEXT_STYLES: Array = [[10, false], [12, false], [12, true], [14, true], [16, true],
		[20, true], [22, true]]

const SKILL_BADGE_SIZE: Vector2 = Vector2(26.0, 26.0)
const SKILL_ICON_SIZE: Vector2 = Vector2(20.0, 20.0)
const SKILL_COLUMNS: int = 3

## Distance from the HUD's top-right corner to the panel's top-right corner
## (x = 30 lines it up with the score label).
@export var panel_offset: Vector2 = Vector2(30, 52)
@export var panel_width: float = 120.0
@export var combo_bar_width: float = 44.0
## Seconds the previous run's summary stays on screen.
@export var results_time: float = 3.0
## Vertical shift of the summary from the screen centre (negative = up).
@export var results_offset_y: float = -45.0

var _total_label: Label
var _mult_label: Label
var _mult_settings: LabelSettings
var _combo_fill: ColorRect
var _diamond_icon: TextureRect
var _diamond_label: Label
var _sound: AudioStreamPlayer
var _skills_grid: GridContainer
var _skill_badges: Dictionary = {}
var _skill_textures: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not GameManager.arcade_mode_active:
		hide()
		set_process(false)
		return
	_build_panel()
	_build_skills_tray()
	ArcadeManager.run_score_changed.connect(_on_run_score_changed)
	ArcadeManager.multiplier_changed.connect(_on_multiplier_changed)
	ArcadeManager.diamonds_earned.connect(_on_diamonds_earned)
	ArcadeManager.skill_upgraded.connect(_on_skill_upgraded)
	_on_run_score_changed(ArcadeManager.run_score)
	_on_multiplier_changed(ArcadeManager.multiplier)
	_diamond_label.text = str(CurrencyManager.diamonds)
	_refresh_skills_tray()
	_show_results(ArcadeManager.take_last_results())


func _process(_delta: float) -> void:
	_combo_fill.size.x = roundf(combo_bar_width * ArcadeManager.get_combo_ratio())


# --- Panel ---------------------------------------------------------------------

func _build_panel() -> void:
	var panel: VBoxContainer = VBoxContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_constant_override("separation", 0)
	# Anchored to the top-right corner so it follows the score label on wide screens
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -panel_offset.x - panel_width
	panel.offset_right = -panel_offset.x
	panel.offset_top = panel_offset.y
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_child(panel)

	var total_row: HBoxContainer = _row(panel)
	total_row.add_child(_label("TOTAL", 10, Color.TRANSPARENT, DIM))
	_total_label = _label("0", 16, CYAN)
	total_row.add_child(_total_label)

	var mult_row: HBoxContainer = _row(panel)
	_mult_label = _label("x1", 22, PINK, PINK_DARK)
	_mult_settings = _mult_label.label_settings
	_mult_settings.shadow_color = PINK_SHADOW
	mult_row.add_child(_mult_label)

	# Combo bar: drains while no kill keeps the multiplier going
	var bar_row: HBoxContainer = _row(panel)
	var bar: ColorRect = ColorRect.new()
	bar.custom_minimum_size = Vector2(combo_bar_width, 3)
	bar.color = Color(0.03, 0.08, 0.09, 0.85)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_row.add_child(bar)
	_combo_fill = ColorRect.new()
	_combo_fill.color = PINK
	_combo_fill.size = Vector2(0, 3)
	_combo_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(_combo_fill)

	var diamond_row: HBoxContainer = _row(panel)
	diamond_row.add_theme_constant_override("separation", 3)
	_diamond_icon = TextureRect.new()
	_diamond_icon.texture = DIAMOND_TEXTURE
	_diamond_icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	_diamond_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	diamond_row.add_child(_diamond_icon)
	_diamond_label = _label("0", 16, CYAN)
	diamond_row.add_child(_diamond_label)

	_sound = AudioStreamPlayer.new()
	_sound.stream = DIAMOND_SOUND
	_sound.bus = &"SFX"
	_sound.pitch_scale = 1.3
	add_child(_sound)


# --- Bottom-right active roguelike skills tray ----------------------------------

## Shows upgraded Arcade powerups in the bottom-right corner (hidden/clean until at least
## one skill has been upgraded). Uses up to 3 columns so it never overlaps the bottom timer.
func _build_skills_tray() -> void:
	_skills_grid = GridContainer.new()
	_skills_grid.columns = SKILL_COLUMNS
	_skills_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skills_grid.add_theme_constant_override("h_separation", 4)
	_skills_grid.add_theme_constant_override("v_separation", 4)
	_skills_grid.anchor_left = 1.0
	_skills_grid.anchor_right = 1.0
	_skills_grid.anchor_top = 1.0
	_skills_grid.anchor_bottom = 1.0
	_skills_grid.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_skills_grid.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_skills_grid.offset_left = -24.0
	_skills_grid.offset_right = -24.0
	_skills_grid.offset_top = -28.0
	_skills_grid.offset_bottom = -28.0
	_skills_grid.visible = false
	add_child(_skills_grid)


func _refresh_skills_tray(highlight_skill: StringName = &"") -> void:
	if not is_instance_valid(_skills_grid):
		return
	var active_count: int = 0
	for entry in ArcadeManager.ARCADE_SKILLS:
		var skill_id: StringName = entry["id"]
		var level: int = ArcadeManager.get_skill_level(skill_id)
		if level <= 0:
			if _skill_badges.has(skill_id):
				var old_badge: Control = _skill_badges[skill_id]["root"]
				if is_instance_valid(old_badge):
					old_badge.queue_free()
				_skill_badges.erase(skill_id)
			continue
		active_count += 1
		var maxed: bool = ArcadeManager.is_skill_maxed(skill_id)
		if not _skill_badges.has(skill_id):
			_create_skill_badge(entry)
		_update_skill_badge(skill_id, level, maxed)
		if skill_id == highlight_skill and _skill_badges.has(skill_id):
			var root: Control = _skill_badges[skill_id]["root"]
			if is_instance_valid(root):
				_pop_pausable(root, 1.35)
	_skills_grid.visible = active_count > 0
	if active_count > 0:
		var min_sz: Vector2 = _skills_grid.get_combined_minimum_size()
		_skills_grid.offset_left = _skills_grid.offset_right - min_sz.x
		_skills_grid.offset_top = _skills_grid.offset_bottom - min_sz.y


func _create_skill_badge(entry: Dictionary) -> void:
	var skill_id: StringName = entry["id"]

	var badge: Panel = Panel.new()
	badge.custom_minimum_size = SKILL_BADGE_SIZE
	badge.size = SKILL_BADGE_SIZE
	badge.pivot_offset = SKILL_BADGE_SIZE * 0.5
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skills_grid.add_child(badge)

	var icon: TextureRect = TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.position = (SKILL_BADGE_SIZE - SKILL_ICON_SIZE) * 0.5 + Vector2(-1.0, -1.0)
	icon.size = SKILL_ICON_SIZE
	var tex: Texture2D = _get_skill_texture(entry)
	if tex != null:
		icon.texture = tex
	badge.add_child(icon)

	var lv_label: Label = _label("x1", 12, CYAN)
	lv_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lv_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	lv_label.position = Vector2(0.0, SKILL_BADGE_SIZE.y - 12.0)
	lv_label.size = Vector2(SKILL_BADGE_SIZE.x - 1.0, 12.0)
	badge.add_child(lv_label)

	_skill_badges[skill_id] = {
		"root": badge,
		"label": lv_label,
	}


func _update_skill_badge(skill_id: StringName, level: int, maxed: bool) -> void:
	if not _skill_badges.has(skill_id):
		return
	var refs: Dictionary = _skill_badges[skill_id]
	var badge: Panel = refs["root"]
	var lv_label: Label = refs["label"]

	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.045, 0.015, 0.88) if maxed else Color(0.01, 0.04, 0.055, 0.88)
	style.border_color = GOLD if maxed else CYAN
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.anti_aliasing = false
	badge.add_theme_stylebox_override("panel", style)

	lv_label.text = "x%d" % level
	lv_label.label_settings.outline_color = GOLD if maxed else CYAN
	lv_label.label_settings.font_color = GOLD_DARK if maxed else TEXT_DARK


func _get_skill_texture(entry: Dictionary) -> Texture2D:
	var skill_id: StringName = entry["id"]
	if _skill_textures.has(skill_id):
		return _skill_textures[skill_id]
	var path: String = String(entry.get("icon_path", ""))
	if not path.is_empty() and ResourceLoader.exists(path):
		var tex: Texture2D = ResourceLoader.load(path, "Texture2D") as Texture2D
		_skill_textures[skill_id] = tex
		return tex
	return null


func _pop_pausable(node: Control, peak: float = 1.35) -> void:
	node.pivot_offset = SKILL_BADGE_SIZE * 0.5
	var tween: Tween = node.create_tween() \
			.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	tween.tween_property(node, "scale", Vector2(peak, peak), 0.08)
	tween.tween_property(node, "scale", Vector2.ONE, 0.14) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _row(parent: Control) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)
	return row


## Pixel label. A transparent outline gives a flat label (no outline, no shadow).
func _label(text: String, font_size: int, outline: Color, fill: Color = TEXT_DARK) -> Label:
	var label: Label = Label.new()
	label.label_settings = _settings(font_size, outline, fill)
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


static func _settings(font_size: int, outline: Color, fill: Color) -> LabelSettings:
	var settings: LabelSettings = FontManager.pixel_label_settings(font_size)
	settings.font_color = fill
	if outline.a == 0.0:
		settings.outline_size = 0
		settings.shadow_size = 0
	else:
		settings.outline_color = outline
	return settings


## The LabelSettings of TEXT_STYLES, for the shader warm-up (shader_warmup.gd).
static func text_styles() -> Array[LabelSettings]:
	var styles: Array[LabelSettings] = []
	for style: Array in TEXT_STYLES:
		styles.append(_settings(style[0], CYAN if style[1] else Color.TRANSPARENT, TEXT_DARK))
	return styles


func _pop(node: Control, peak: float = 1.35) -> void:
	node.pivot_offset = node.size / 2.0
	var tween: Tween = node.create_tween()
	tween.tween_property(node, "scale", Vector2(peak, peak), 0.07)
	tween.tween_property(node, "scale", Vector2.ONE, 0.12)


# --- Signals ---------------------------------------------------------------------

func _on_run_score_changed(run_score: int) -> void:
	_total_label.text = str(run_score)


func _on_skill_upgraded(skill_id: StringName, _new_level: int) -> void:
	_refresh_skills_tray(skill_id)


func _on_multiplier_changed(multiplier: int) -> void:
	_mult_label.text = "x" + str(multiplier)
	# x1 stays quiet; any real multiplier lights up pink
	_mult_settings.outline_color = PINK if multiplier > 1 else DIM
	_mult_label.modulate.a = 1.0 if multiplier > 1 else 0.7
	if multiplier > 1:
		_pop(_mult_label, 1.5)


func _on_diamonds_earned(amount: int, _run_diamonds: int) -> void:
	_diamond_label.text = str(CurrencyManager.diamonds)
	_pop(_diamond_icon, 1.6)
	_pop(_diamond_label)
	_sound.play()
	# Floating "+N" over the counter
	var plus: Label = _label("+" + str(amount), 14, CYAN)
	add_child(plus)
	plus.global_position = _diamond_label.global_position + Vector2(-6, -12)
	var tween: Tween = plus.create_tween()
	tween.tween_property(plus, "position:y", plus.position.y - 10.0, 0.6)
	tween.parallel().tween_property(plus, "modulate:a", 0.0, 0.6).set_delay(0.2)
	tween.tween_callback(plus.queue_free)


# --- Previous run summary ------------------------------------------------------------

func _show_results(results: Dictionary) -> void:
	if results.is_empty():
		return
	var panel: PanelContainer = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.08, 0.09, 0.92)
	style.border_color = Color(0.0157, 0.855, 1.0)
	style.set_border_width_all(1)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 3
	style.content_margin_bottom = 5
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)

	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	panel.add_child(box)
	box.add_child(_centered(_label("RUN OVER", 20, CYAN)))
	var phase_text: String = tr("PHASE %d   SCORE %d") % [int(results["phase"]),
			int(results["score"])]
	box.add_child(_centered(_label(phase_text, 12, Color.TRANSPARENT, LIGHT)))
	if results["new_best"]:
		box.add_child(_centered(_label("NEW BEST!", 14, PINK, PINK_DARK)))
	else:
		var best_text: String = tr("BEST %d") % int(results["best_score"])
		box.add_child(_centered(_label(best_text, 12, Color.TRANSPARENT, DIM)))

	var reward_row: HBoxContainer = HBoxContainer.new()
	reward_row.alignment = BoxContainer.ALIGNMENT_CENTER
	reward_row.add_theme_constant_override("separation", 3)
	reward_row.add_child(_label("+" + str(int(results["diamonds"])), 16, CYAN))
	var icon: TextureRect = TextureRect.new()
	icon.texture = DIAMOND_TEXTURE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	reward_row.add_child(icon)
	box.add_child(reward_row)

	# Centred on the screen (the HUD itself is shifted inside the arena's UILayer)
	panel.reset_size()
	var view: Vector2 = get_viewport().get_visible_rect().size
	var top_left: Vector2 = (view - panel.size) / 2.0 + Vector2(0, results_offset_y)
	panel.global_position = top_left.round()

	panel.modulate.a = 0.0
	var tween: Tween = panel.create_tween()
	tween.tween_property(panel, "modulate:a", 1.0, 0.25)
	tween.tween_interval(results_time)
	tween.tween_property(panel, "modulate:a", 0.0, 0.5)
	tween.tween_callback(panel.queue_free)


func _centered(label: Label) -> Label:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label
